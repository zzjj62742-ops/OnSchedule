import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/task_item.dart';

enum AlarmSource { task, course }

enum AlarmStatus { scheduled, fired, snoozed }

enum TaskAlarmBadgeState {
  none,
  activeScheduled,
  firedToday,
  snoozed,
  pendingFutureWindow,
  missingPermission,
}

class BuiltInAlarmEntry {
  final String id;
  final AlarmSource source;
  final String title;
  final String date; // YYYY-MM-DD (local)
  final int hour;
  final int minute;
  final int triggerAtMs;
  final AlarmStatus status;
  final int? snoozeUntilMs;

  const BuiltInAlarmEntry({
    required this.id,
    required this.source,
    required this.title,
    required this.date,
    required this.hour,
    required this.minute,
    required this.triggerAtMs,
    this.status = AlarmStatus.scheduled,
    this.snoozeUntilMs,
  });

  String get identity => '$id|$date|$hour|$minute|$title';

  String get formattedTime =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  BuiltInAlarmEntry copyWith({
    String? id,
    AlarmSource? source,
    String? title,
    String? date,
    int? hour,
    int? minute,
    int? triggerAtMs,
    AlarmStatus? status,
    int? snoozeUntilMs,
    bool clearSnooze = false,
  }) =>
      BuiltInAlarmEntry(
        id: id ?? this.id,
        source: source ?? this.source,
        title: title ?? this.title,
        date: date ?? this.date,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        triggerAtMs: triggerAtMs ?? this.triggerAtMs,
        status: status ?? this.status,
        snoozeUntilMs: clearSnooze ? null : (snoozeUntilMs ?? this.snoozeUntilMs),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'source': source.name,
        'title': title,
        'date': date,
        'hour': hour,
        'minute': minute,
        'triggerAtMs': triggerAtMs,
        'status': status.name,
        if (snoozeUntilMs != null) 'snoozeUntilMs': snoozeUntilMs,
      };

  factory BuiltInAlarmEntry.fromJson(Map<String, dynamic> json) {
    final sourceStr = json['source'] as String? ?? 'task';
    final statusStr = json['status'] as String? ?? 'scheduled';
    return BuiltInAlarmEntry(
      id: json['id'] as String? ?? '',
      source: sourceStr == 'course' ? AlarmSource.course : AlarmSource.task,
      title: json['title'] as String? ?? '',
      date: json['date'] as String? ?? '',
      hour: (json['hour'] as num?)?.toInt() ?? 0,
      minute: (json['minute'] as num?)?.toInt() ?? 0,
      triggerAtMs: (json['triggerAtMs'] as num?)?.toInt() ?? 0,
      status: AlarmStatus.values.firstWhere(
        (s) => s.name == statusStr,
        orElse: () => AlarmStatus.scheduled,
      ),
      snoozeUntilMs: (json['snoozeUntilMs'] as num?)?.toInt(),
    );
  }
}

class BuiltInAlarmPlan {
  final List<BuiltInAlarmEntry> toCancel;
  final List<BuiltInAlarmEntry> toSchedule;
  final List<BuiltInAlarmEntry> keep;
  final List<BuiltInAlarmEntry> windowEntries;

  const BuiltInAlarmPlan({
    required this.toCancel,
    required this.toSchedule,
    required this.keep,
    required this.windowEntries,
  });
}

class BuiltInAlarmService {
  BuiltInAlarmService._();

  static const prefTaskAlarmEnabled = 'builtin_alarm_task_enabled_v1';
  static const prefCourseAlarmEnabled = 'builtin_alarm_course_enabled_v1';
  static const prefFullScreenEnabled = 'builtin_alarm_fullscreen_v1';
  static const prefRegistry = 'builtin_alarm_registry_v1';
  static const prefLastAuditSummary = 'builtin_alarm_last_summary_v1';

  static String dateKey(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static bool isInWindow(String dateKeyStr, DateTime now) {
    final local = now.toLocal();
    final todayKey = dateKey(local);
    final tomorrowKey =
        dateKey(DateTime(local.year, local.month, local.day + 1));
    return dateKeyStr == todayKey || dateKeyStr == tomorrowKey;
  }

  static String cleanTitle(String raw) {
    final s = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    return s.length <= 60 ? s : s.substring(0, 60);
  }

  /// Reconciles managed built-in alarms strictly against `[today 00:00, tomorrow 24:00)`.
  ///
  /// Rules:
  /// - Only tasks with explicit `reminderAt` are eligible when [taskAlarmEnabled] is true.
  /// - Course candidates are eligible when [courseAlarmEnabled] is true.
  /// - Entries outside `[today 00:00, tomorrow 24:00)`, completed/deleted/trashed tasks,
  ///   cleared reminders, or outdated time/title entries are placed in `toCancel`.
  /// - Already-passed today entries whose task is still uncompleted remain in
  ///   `windowEntries` with `AlarmStatus.fired` (never deleted while still today,
  ///   and never re-armed to ring retroactively).
  static BuiltInAlarmPlan reconcileWindow({
    required DateTime now,
    required List<TaskItem> tasks,
    required List<BuiltInAlarmEntry> courseCandidates,
    required List<BuiltInAlarmEntry> existing,
    required bool taskAlarmEnabled,
    required bool courseAlarmEnabled,
  }) {
    final localNow = now.toLocal();
    final nowMs = localNow.millisecondsSinceEpoch;
    final desiredById = <String, BuiltInAlarmEntry>{};

    if (taskAlarmEnabled) {
      for (final task in tasks) {
        if (task.isCompleted || task.isTrashed || task.isDeleted) continue;
        final reminder = task.reminderAt?.toLocal();
        if (reminder == null) continue;
        final dKey = dateKey(reminder);
        if (!isInWindow(dKey, localNow)) continue;
        desiredById[task.id] = BuiltInAlarmEntry(
          id: task.id,
          source: AlarmSource.task,
          title: cleanTitle(task.title),
          date: dKey,
          hour: reminder.hour,
          minute: reminder.minute,
          triggerAtMs: reminder.millisecondsSinceEpoch,
          status: reminder.millisecondsSinceEpoch > nowMs
              ? AlarmStatus.scheduled
              : AlarmStatus.fired,
        );
      }
    }

    if (courseAlarmEnabled) {
      for (final c in courseCandidates) {
        if (!isInWindow(c.date, localNow)) continue;
        desiredById[c.id] = c.copyWith(
          title: cleanTitle(c.title),
          status: c.triggerAtMs > nowMs
              ? AlarmStatus.scheduled
              : AlarmStatus.fired,
          clearSnooze: true,
        );
      }
    }

    final toCancel = <BuiltInAlarmEntry>[];
    final keep = <BuiltInAlarmEntry>[];
    final keptIds = <String>{};

    for (final old in existing) {
      if (old.id.isEmpty) continue;
      if (!isInWindow(old.date, localNow)) {
        toCancel.add(old);
        continue;
      }
      final desired = desiredById[old.id];
      if (desired == null || old.identity != desired.identity) {
        toCancel.add(old);
        continue;
      }
      if (!keptIds.add(old.id)) {
        toCancel.add(old);
        continue;
      }
      if (old.status == AlarmStatus.snoozed &&
          (old.snoozeUntilMs ?? 0) > nowMs) {
        keep.add(old);
      } else if (old.triggerAtMs <= nowMs) {
        keep.add(old.copyWith(status: AlarmStatus.fired, clearSnooze: true));
      } else {
        keep.add(old.copyWith(status: AlarmStatus.scheduled, clearSnooze: true));
      }
    }

    final toSchedule = <BuiltInAlarmEntry>[];
    final windowById = <String, BuiltInAlarmEntry>{
      for (final e in keep) e.id: e,
    };

    for (final entry in desiredById.values) {
      if (keptIds.contains(entry.id)) continue;
      if (entry.triggerAtMs > nowMs) {
        final scheduled =
            entry.copyWith(status: AlarmStatus.scheduled, clearSnooze: true);
        toSchedule.add(scheduled);
        windowById[entry.id] = scheduled;
      } else {
        final fired =
            entry.copyWith(status: AlarmStatus.fired, clearSnooze: true);
        windowById[entry.id] = fired;
      }
    }

    final windowEntries = windowById.values.toList()
      ..sort((a, b) => a.triggerAtMs.compareTo(b.triggerAtMs));

    return BuiltInAlarmPlan(
      toCancel: toCancel,
      toSchedule: toSchedule,
      keep: keep,
      windowEntries: windowEntries,
    );
  }

  static TaskAlarmBadgeState badgeForTask({
    required TaskItem task,
    required DateTime now,
    required bool taskAlarmEnabled,
    required bool canScheduleExact,
    required List<BuiltInAlarmEntry> windowEntries,
  }) {
    if (task.isCompleted ||
        task.isTrashed ||
        task.isDeleted ||
        task.reminderAt == null ||
        !taskAlarmEnabled) {
      return TaskAlarmBadgeState.none;
    }
    for (final entry in windowEntries) {
      if (entry.id != task.id) continue;
      return switch (entry.status) {
        AlarmStatus.snoozed => TaskAlarmBadgeState.snoozed,
        AlarmStatus.fired => TaskAlarmBadgeState.firedToday,
        AlarmStatus.scheduled => canScheduleExact
            ? TaskAlarmBadgeState.activeScheduled
            : TaskAlarmBadgeState.missingPermission,
      };
    }
    if (task.reminderAt!.toLocal().isAfter(now.toLocal())) {
      return TaskAlarmBadgeState.pendingFutureWindow;
    }
    return TaskAlarmBadgeState.none;
  }

  static List<BuiltInAlarmEntry> loadRegistry(SharedPreferences? prefs) {
    final raw = prefs?.getString(prefRegistry);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((e) => BuiltInAlarmEntry.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveRegistry(
    SharedPreferences? prefs,
    List<BuiltInAlarmEntry> entries,
  ) async {
    await prefs?.setString(
      prefRegistry,
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
  }
}
