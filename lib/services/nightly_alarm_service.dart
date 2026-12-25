import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/task_item.dart';

class ManagedAlarm {
  final String taskId;
  final String date; // YYYY-MM-DD (local date of the alarm)
  final int hour;
  final int minute;
  final String message;

  const ManagedAlarm({
    required this.taskId,
    required this.date,
    required this.hour,
    required this.minute,
    required this.message,
  });

  String get identity => '$date|$hour|$minute|$message';
  String get formattedTime =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
        'taskId': taskId,
        'date': date,
        'hour': hour,
        'minute': minute,
        'message': message,
      };

  factory ManagedAlarm.fromJson(Map<String, dynamic> json) => ManagedAlarm(
        taskId: json['taskId'] as String? ?? '',
        date: json['date'] as String? ?? '',
        hour: json['hour'] as int? ?? 0,
        minute: json['minute'] as int? ?? 0,
        message: json['message'] as String? ?? '',
      );
}

class RolloverPlan {
  final String tomorrowKey;
  final List<ManagedAlarm> toDismiss;
  final List<ManagedAlarm> toSet;
  final List<ManagedAlarm> keep;

  const RolloverPlan({
    required this.tomorrowKey,
    required this.toDismiss,
    required this.toSet,
    required this.keep,
  });
}

class RolloverResult {
  final String tomorrowKey;
  final int dismissed;
  final int created;
  final int skippedExisting;
  final List<String> errors;

  const RolloverResult({
    required this.tomorrowKey,
    required this.dismissed,
    required this.created,
    required this.skippedExisting,
    required this.errors,
  });
}

class NightlyAlarmService {
  NightlyAlarmService._();

  static const prefEnabled = 'nightly_alarm_rollover_enabled';
  static const prefRolloverHour = 'nightly_alarm_rollover_hour';
  static const prefRolloverMinute = 'nightly_alarm_rollover_minute';
  static const prefRegistry = 'nightly_managed_alarms';
  static const prefLastDate = 'nightly_last_run_date';
  static const prefLastSummary = 'nightly_last_summary';
  static const labelPrefix = '如期 · ';
  static const rolloverHour = 20;
  static const rolloverMinute = 0;

  static int rolloverHourOf(SharedPreferences? prefs) {
    final v = prefs?.getInt(prefRolloverHour) ?? rolloverHour;
    return v >= 0 && v <= 23 ? v : rolloverHour;
  }

  static int rolloverMinuteOf(SharedPreferences? prefs) {
    final v = prefs?.getInt(prefRolloverMinute) ?? rolloverMinute;
    return v >= 0 && v <= 59 ? v : rolloverMinute;
  }

  static String formatTime(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  static String dateKey(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Builds a clean, concise system alarm label owned by OnSchedule so
  /// nightly cleanup only targets alarms created by this app.
  static String formatLabel(TaskItem task) {
    final title = task.title.replaceAll(RegExp(r'\s+'), ' ').trim();
    final labeled =
        title.startsWith(labelPrefix) ? title : '$labelPrefix$title';
    return labeled.length <= 40 ? labeled : labeled.substring(0, 40);
  }

  static DateTime nextRolloverTime(
    DateTime now, {
    int hour = rolloverHour,
    int minute = rolloverMinute,
  }) {
    final local = now.toLocal();
    final todayRun = DateTime(
      local.year,
      local.month,
      local.day,
      hour,
      minute,
    );
    return local.isBefore(todayRun)
        ? todayRun
        : DateTime(
            local.year,
            local.month,
            local.day + 1,
            hour,
            minute,
          );
  }

  /// Computes which previously managed system alarms should be dismissed and
  /// which target task alarms should be created. Unchanged entries are kept
  /// untouched to avoid duplicate alarms or unnecessary Clock intents.
  ///
  /// When [includeToday] is false (default, used by nightly automatic rollover),
  /// only tomorrow's 24-hour window is synced. When [includeToday] is true
  /// (manual sync or foreground auto catch-up), remaining upcoming tasks for
  /// today (`when > now`) plus tomorrow's 24 hours are synced.
  static RolloverPlan planRollover({
    required DateTime now,
    required List<TaskItem> tasks,
    required List<ManagedAlarm> existing,
    required DateTime? Function(TaskItem) effectiveTimeOf,
    bool includeToday = false,
  }) {
    final localNow = now.toLocal();
    final todayKey = dateKey(localNow);
    final tomorrow = DateTime(localNow.year, localNow.month, localNow.day + 1);
    final tomorrowKey = dateKey(tomorrow);
    final allowedDates = includeToday ? {todayKey, tomorrowKey} : {tomorrowKey};

    final desiredById = <String, ManagedAlarm>{};
    final occupiedSlots = <int, String>{}; // hour*60+minute -> date (today wins)
    final candidates = <({DateTime when, ManagedAlarm item})>[];

    for (final task in tasks) {
      if (task.isCompleted || task.isTrashed || task.isDeleted) continue;
      final when = effectiveTimeOf(task)?.toLocal();
      if (when == null) continue;
      final dKey = dateKey(when);
      if (!allowedDates.contains(dKey)) continue;
      if (dKey == todayKey && !when.isAfter(localNow)) continue;
      candidates.add((
        when: when,
        item: ManagedAlarm(
          taskId: task.id,
          date: dKey,
          hour: when.hour,
          minute: when.minute,
          message: formatLabel(task),
        ),
      ));
    }
    candidates.sort((a, b) => a.when.compareTo(b.when));

    for (final c in candidates) {
      final slot = c.item.hour * 60 + c.item.minute;
      final ownerDate = occupiedSlots[slot];
      // Android SET_ALARM has no date field; if today already occupies this
      // HH:mm slot, don't overwrite it with tomorrow's same-time alarm.
      if (ownerDate != null && ownerDate != c.item.date) continue;
      occupiedSlots[slot] = c.item.date;
      desiredById[c.item.identity] = c.item;
    }

    final existingById = <String, ManagedAlarm>{};
    final toDismiss = <ManagedAlarm>[];
    final keep = <ManagedAlarm>[];
    for (final item in existing) {
      if (allowedDates.contains(item.date) &&
          desiredById.containsKey(item.identity)) {
        if (existingById.containsKey(item.identity)) {
          continue;
        }
        keep.add(item);
        existingById[item.identity] = item;
      } else {
        toDismiss.add(item);
      }
    }

    final toSet = <ManagedAlarm>[
      for (final entry in desiredById.entries)
        if (!existingById.containsKey(entry.key)) entry.value
    ]..sort((a, b) {
        final dCmp = a.date.compareTo(b.date);
        if (dCmp != 0) return dCmp;
        final cmp = (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);
        return cmp != 0 ? cmp : a.message.compareTo(b.message);
      });

    return RolloverPlan(
      tomorrowKey: tomorrowKey,
      toDismiss: toDismiss,
      toSet: toSet,
      keep: keep,
    );
  }

  static List<ManagedAlarm> loadRegistry(SharedPreferences? prefs) {
    final raw = prefs?.getString(prefRegistry);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((e) => ManagedAlarm.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveRegistry(
    SharedPreferences? prefs,
    List<ManagedAlarm> items,
  ) async {
    await prefs?.setString(
      prefRegistry,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  static Future<void> recordManualAlarm(
    SharedPreferences? prefs,
    ManagedAlarm alarm,
  ) async {
    final current = loadRegistry(prefs)
        .where((e) => e.identity != alarm.identity)
        .toList();
    current.add(alarm);
    await saveRegistry(prefs, current);
  }
}
