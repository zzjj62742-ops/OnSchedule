import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:onschedule/language.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/holiday_engine.dart';
import '../models/planning.dart';
import '../models/task_item.dart';
import 'built_in_alarm_service.dart';
import 'desktop_service.dart';

class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Timer? _desktopTimer;
  VoidCallback? onWindowsAlarm;
  final Set<String> _firedKeys = {};
  SharedPreferences? _prefs;
  int defaultHour = 8;

  bool get taskAlarmEnabled =>
      _prefs?.getBool(BuiltInAlarmService.prefTaskAlarmEnabled) ?? true;
  bool get courseAlarmEnabled =>
      _prefs?.getBool(BuiltInAlarmService.prefCourseAlarmEnabled) ?? true;
  bool get fullScreenAlarmEnabled =>
      _prefs?.getBool(BuiltInAlarmService.prefFullScreenEnabled) ?? true;

  Future<void> setTaskAlarmEnabled(bool value) async {
    await _prefs?.setBool(BuiltInAlarmService.prefTaskAlarmEnabled, value);
  }

  Future<void> setCourseAlarmEnabled(bool value) async {
    await _prefs?.setBool(BuiltInAlarmService.prefCourseAlarmEnabled, value);
  }

  Future<void> setFullScreenAlarmEnabled(bool value) async {
    await _prefs?.setBool(BuiltInAlarmService.prefFullScreenEnabled, value);
  }

  Future<void> setHour(int hour, List<TaskItem> tasks) async {
    defaultHour = hour;
    await _prefs?.setInt('dueHour', hour);
    await rescheduleAll(tasks);
  }

  DateTime? automaticTime(DateTime? deadline, DateTime created) {
    if (defaultHour < 0 || deadline == null) return null;
    final due = deadline.toLocal();
    final morning = DateTime(due.year, due.month, due.day, defaultHour);
    if (isDateOnlyDue(due) && created.isAfter(morning)) return null;
    return morning.isAfter(due) || created.isAfter(morning) ? due : morning;
  }

  DateTime? effectiveTime(TaskItem task) {
    if (task.isCompleted || task.isTrashed || task.isDeleted) return null;
    return task.reminderAt?.toLocal() ??
        automaticTime(task.dueDate, task.createdAt);
  }

  String autoLabel(DateTime? deadline, DateTime created) {
    final time = automaticTime(deadline, created);
    if (time == null) return tr('定时提醒', 'Reminder');
    return tr(
      '自动 ${time.hour.toString().padLeft(2, "0")}:${time.minute.toString().padLeft(2, "0")}',
      'Auto ${time.hour.toString().padLeft(2, "0")}:${time.minute.toString().padLeft(2, "0")}',
    );
  }

  Future<void> init() async {
    if (_initialized) return;
    try {
      _prefs = await SharedPreferences.getInstance();
      defaultHour = _prefs?.getInt('dueHour') ?? 8;
      _firedKeys.addAll(_prefs?.getStringList('remindersSent') ?? []);
    } catch (_) {}
    try {
      tz_data.initializeTimeZones();
      await _configureLocalTimeZone();
    } catch (_) {}

    if (Platform.isAndroid) {
      try {
        const androidInit =
            AndroidInitializationSettings('@mipmap/ic_launcher');
        const initSettings = InitializationSettings(android: androidInit);
        await _plugin.initialize(initSettings);
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      } catch (_) {}
    }

    _initialized = true;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<bool> canScheduleExactAlarms() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestExact(List<TaskItem> tasks) async {
    try {
      if (await _android?.canScheduleExactNotifications() != true) {
        await _android?.requestExactAlarmsPermission();
      }
      if (await _android?.canScheduleExactNotifications() != true) return false;
      await rescheduleAll(tasks);
      return true;
    } catch (e) {
      debugPrint('精确提醒未启用：$e');
      return false;
    }
  }

  Future<void> _schedule(
      Future<void> Function(AndroidScheduleMode) schedule) async {
    try {
      if (await _android?.canScheduleExactNotifications() == true) {
        await schedule(AndroidScheduleMode.exactAllowWhileIdle);
        return;
      }
    } catch (e) {
      debugPrint('使用普通提醒：$e');
    }
    await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
  }

  Future<void> _configureLocalTimeZone() async {
    if (!Platform.isAndroid) return;
    try {
      final id = await const MethodChannel('onschedule/widget')
          .invokeMethod<String>('timezone');
      if (id != null) {
        tz.setLocalLocation(tz.getLocation(id));
        return;
      }
    } catch (e) {
      debugPrint(e.runtimeType.toString());
    }
    final now = DateTime.now();
    final offset = now.timeZoneOffset.inMilliseconds;
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (location.currentTimeZone.offset == offset) {
        tz.setLocalLocation(location);
        if (location.currentTimeZone.abbreviation == now.timeZoneName) return;
      }
    }
  }

  static const _holidayIdBase = 0x70000000;
  static const _holidayIdSpan = 0x0ffff000;
  static const _focusId = 0x7fffffff;

  static int notificationId(String taskId) {
    final bytes = sha256.convert(utf8.encode(taskId)).bytes;
    return 1 +
        (((bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3]) %
            (_holidayIdBase - 1));
  }

  static int holidayNotificationId(String eventKey) {
    final bytes = sha256.convert(utf8.encode(eventKey)).bytes;
    final raw =
        (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
    return _holidayIdBase + (raw.abs() % _holidayIdSpan);
  }

  bool _handledByBuiltInAlarm(TaskItem task) {
    if (!Platform.isAndroid || !taskAlarmEnabled || task.reminderAt == null) {
      return false;
    }
    return BuiltInAlarmService.isInWindow(
      BuiltInAlarmService.dateKey(task.reminderAt!),
      DateTime.now(),
    );
  }

  Future<void> scheduleForTask(TaskItem task) async {
    await cancelForTask(task.id);
    if (_handledByBuiltInAlarm(task)) return;
    final localTime = effectiveTime(task);
    if (localTime == null) return;
    if (localTime.isBefore(DateTime.now())) return;

    if (Platform.isAndroid) {
      final scheduledDate = tz.TZDateTime.from(localTime, tz.local);
      final androidDetails = AndroidNotificationDetails(
        'onschedule_alarms_v2',
        tr('任务提醒通知', 'Task reminders'),
        channelDescription:
            tr('如期清单的任务到期提醒通知', 'OnSchedule due reminders'),
        importance: Importance.high,
        priority: Priority.high,
      );
      final details = NotificationDetails(android: androidDetails);

      try {
        await _schedule((mode) => _plugin.zonedSchedule(
              notificationId(task.id),
              task.title,
              task.notes.isNotEmpty ? task.notes : tr('任务到期提醒', 'Task due'),
              scheduledDate,
              details,
              androidScheduleMode: mode,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
            ));
      } catch (_) {}
    }
  }

  Future<void> cancelForTask(String taskId) async {
    if (Platform.isAndroid && _initialized) {
      await _plugin.cancel(notificationId(taskId));
    }
  }

  DateTime? _focusEnd;
  String _focusMessage = '';

  Future<bool> isIgnoringBatteryOptimizations() async {
    if (!Platform.isAndroid) return false;
    try {
      return await const MethodChannel('onschedule/widget')
              .invokeMethod<bool>('isIgnoringBatteryOptimizations') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestIgnoreBatteryOptimizations() async {
    if (!Platform.isAndroid) return false;
    try {
      return await const MethodChannel('onschedule/widget')
              .invokeMethod<bool>('requestIgnoreBatteryOptimizations') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openAppDetailsSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      return await const MethodChannel('onschedule/widget')
              .invokeMethod<bool>('openAppDetailsSettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openFullScreenIntentSettings() async {
    if (!Platform.isAndroid) return false;
    try {
      return await const MethodChannel('onschedule/widget')
              .invokeMethod<bool>('openFullScreenIntentSettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<({bool ok, bool canScheduleExact})> syncBuiltInAlarms({
    required List<BuiltInAlarmEntry> entries,
    required bool fullScreenEnabled,
  }) async {
    if (!Platform.isAndroid) {
      return (ok: true, canScheduleExact: true);
    }
    try {
      final res = await const MethodChannel('onschedule/widget')
          .invokeMapMethod<String, dynamic>('syncBuiltInAlarms', {
        'entries': entries.map((e) => e.toJson()).toList(),
        'fullScreenEnabled': fullScreenEnabled,
      });
      return (
        ok: res?['ok'] == true,
        canScheduleExact: res?['canScheduleExact'] != false,
      );
    } catch (e) {
      debugPrint('syncBuiltInAlarms: $e');
      return (ok: false, canScheduleExact: false);
    }
  }

  Future<
      ({
        List<BuiltInAlarmEntry> entries,
        String lastSummary,
        bool canScheduleExact,
        bool canUseFullScreenIntent,
      })?> getBuiltInAlarmsStatus() async {
    if (!Platform.isAndroid) return null;
    try {
      final res = await const MethodChannel('onschedule/widget')
          .invokeMapMethod<String, dynamic>('getBuiltInAlarms');
      if (res == null) return null;
      final rawList = res['entries'] as List? ?? const [];
      final entries = rawList
          .whereType<Map>()
          .map((e) => BuiltInAlarmEntry.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty)
          .toList();
      return (
        entries: entries,
        lastSummary: res['lastSummary'] as String? ?? '',
        canScheduleExact: res['canScheduleExact'] != false,
        canUseFullScreenIntent: res['canUseFullScreenIntent'] != false,
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> triggerTestAlarm({
    required bool fullScreenEnabled,
    String title = '测试闹钟 · 响铃正常',
  }) async {
    if (!Platform.isAndroid) {
      if (Platform.isWindows) {
        onWindowsAlarm?.call();
        await showWindowsToast(
          tr('测试闹钟', 'Test alarm'),
          title,
        );
        return true;
      }
      return false;
    }
    try {
      return await const MethodChannel('onschedule/widget')
              .invokeMethod<bool>('triggerTestAlarm', {
            'fullScreenEnabled': fullScreenEnabled,
            'title': title,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> scheduleFocus(DateTime? end, String message) async {
    if (!Platform.isAndroid || !_initialized) return;
    _focusEnd = end;
    _focusMessage = message;
    try {
      await _plugin.cancel(_focusId);
      if (end == null || _focusEnd != end || !end.isAfter(DateTime.now())) {
        return;
      }
      await _schedule((mode) => _plugin.zonedSchedule(
            _focusId,
            tr('如期清单 · 番茄钟', 'OnSchedule · Focus'),
            message,
            tz.TZDateTime.from(end, tz.local),
            NotificationDetails(
              android: AndroidNotificationDetails(
                'focus_timer',
                tr('番茄钟', 'Focus'),
                importance: Importance.high,
                priority: Priority.high,
              ),
            ),
            androidScheduleMode: mode,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          ));
    } catch (e) {
      debugPrint('番茄钟通知未能设置：$e');
    }
  }

  Future<void> rescheduleAll(
    List<TaskItem> tasks, {
    List<HolidayNotificationEvent> holidayEvents = const [],
  }) async {
    if (!Platform.isAndroid || !_initialized) return;
    await _plugin.cancelAll();
    if (_focusEnd != null) await scheduleFocus(_focusEnd, _focusMessage);
    for (final task in tasks) {
      if (effectiveTime(task) != null) {
        await scheduleForTask(task);
      }
    }
    final now = DateTime.now();
    for (final event in holidayEvents) {
      if (!event.scheduledAt.isAfter(now)) continue;
      final scheduledDate = tz.TZDateTime.from(event.scheduledAt, tz.local);
      final androidDetails = AndroidNotificationDetails(
        'onschedule_holidays_v1',
        tr('节日提醒', 'Holiday alerts'),
        channelDescription: tr(
          '法定节假日与常见节日的提前提醒通知',
          'Notifications before public holidays and common festivals',
        ),
        importance: Importance.high,
        priority: Priority.high,
      );
      try {
        await _schedule((mode) => _plugin.zonedSchedule(
              holidayNotificationId(event.key),
              event.title,
              event.body,
              scheduledDate,
              NotificationDetails(android: androidDetails),
              androidScheduleMode: mode,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
            ));
      } catch (_) {}
    }
  }

  Future<void>? _toastSetup;
  Future<void> showWindowsToast(String title, String body) async {
    if (!Platform.isWindows) return;
    try {
      await (_toastSetup ??=
          localNotifier.setup(appName: tr('如期清单', 'OnSchedule')));
      final toast = LocalNotification(
        title: title.trim().isEmpty
            ? tr('如期清单提醒', 'OnSchedule reminder')
            : title.trim(),
        body: body.trim().isEmpty
            ? tr('您有一条待办任务到期提醒', 'A task is due')
            : body.trim(),
      );
      var released = false;
      Future<void> release() async {
        if (released) return;
        released = true;
        try {
          await toast.destroy();
        } catch (_) {
          localNotifier.removeListener(toast);
        }
      }

      toast.onClick = () async {
        await release();
        await DesktopService.instance.showWindow();
      };
      toast.onClose = (_) => unawaited(release());
      try {
        await toast.show();
      } catch (_) {
        await release();
        rethrow;
      }
    } catch (error) {
      _toastSetup = null;
      debugPrint('Windows notification unavailable: $error');
    }
  }

  void startForegroundWatcher({
    required List<TaskItem> Function() getTasks,
    required void Function(List<TaskItem> tasks) onReminderTriggered,
    List<HolidayNotificationEvent> Function()? getHolidayEvents,
  }) {
    _desktopTimer?.cancel();
    if (Platform.isAndroid) return;
    _desktopTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      final now = DateTime.now();
      final pending = <TaskItem>[];
      final today = DateTime(now.year, now.month, now.day);
      var firedChanged = false;
      for (final task in getTasks()) {
        final target = effectiveTime(task);
        if (target == null || target.isAfter(now)) continue;
        if (now.difference(target).inMinutes > 2 &&
            !(Platform.isWindows && !target.isBefore(today))) {
          continue;
        }
        final key = '${target.millisecondsSinceEpoch}_${task.id}';
        if (_firedKeys.add(key)) {
          pending.add(task);
          firedChanged = true;
        }
      }
      if (Platform.isWindows && getHolidayEvents != null) {
        for (final event in getHolidayEvents()) {
          final target = event.scheduledAt;
          if (target.isAfter(now)) continue;
          if (now.difference(target).inMinutes > 2 &&
              target.isBefore(today)) {
            continue;
          }
          final key = '${target.millisecondsSinceEpoch}_holiday_${event.key}';
          if (_firedKeys.add(key)) {
            firedChanged = true;
            unawaited(showWindowsToast(event.title, event.body));
          }
        }
      }
      if (!firedChanged) return;
      _firedKeys.removeWhere((key) =>
          (int.tryParse(key.split('_').first) ?? 0) <
          today.subtract(const Duration(days: 1)).millisecondsSinceEpoch);
      unawaited(_prefs?.setStringList('remindersSent', _firedKeys.toList()));
      if (pending.isEmpty) return;
      if (Platform.isWindows) {
        onWindowsAlarm?.call();
        final first = pending.first;
        unawaited(showWindowsToast(
          pending.length == 1
              ? tr('任务提醒：${first.title}', 'Reminder: ${first.title}')
              : tr('有 ${pending.length} 条任务待处理',
                  'Tasks due: ${pending.length}'),
          pending.length == 1
              ? first.notes
              : pending.take(4).map((t) => t.title).join('、'),
        ));
      }
      onReminderTriggered(pending);
    });
  }

  void dispose() {
    _desktopTimer?.cancel();
  }
}
