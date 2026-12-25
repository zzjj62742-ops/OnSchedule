import '../models/planning.dart';
import 'nightly_alarm_service.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:onschedule/language.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:local_notifier/local_notifier.dart';
import 'desktop_service.dart';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/task_item.dart';

class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Timer? _desktopTimer;
  VoidCallback? onWindowsAlarm;
  VoidCallback? onNightlyRolloverRequested;
  bool _pendingRolloverLaunch = false;
  final Set<String> _firedKeys = {};
  SharedPreferences? _prefs;
  int defaultHour = 8;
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
        'Auto ${time.hour.toString().padLeft(2, "0")}:${time.minute.toString().padLeft(2, "0")}');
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
        await _plugin.initialize(
          initSettings,
          onDidReceiveNotificationResponse: (response) {
            if (response.payload == rolloverPayload) {
              onNightlyRolloverRequested?.call();
            }
          },
        );
        final launch = await _plugin.getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp == true &&
            launch?.notificationResponse?.payload == rolloverPayload) {
          _pendingRolloverLaunch = true;
        }

        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      } catch (_) {
        // Never crash app startup if notification init fails on an Android OEM ROM
      }
    }

    _initialized = true;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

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

  static int notificationId(String taskId) {
    final bytes = sha256.convert(utf8.encode(taskId)).bytes;
    return 1 +
        (((bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3]) %
            (_rolloverId - 1));
  }

  Future<void> scheduleForTask(TaskItem task) async {
    await cancelForTask(task.id);
    final localTime = effectiveTime(task);
    if (localTime == null) return;
    if (localTime.isBefore(DateTime.now())) return;

    if (Platform.isAndroid) {
      final scheduledDate = tz.TZDateTime.from(localTime, tz.local);
      final androidDetails = AndroidNotificationDetails(
        'onschedule_alarms_v2',
        tr('任务闹钟提醒', 'Task alarm reminder'),
        channelDescription:
            tr('如期清单的任务到期与闹钟提醒通知', 'OnSchedule due and alarm reminders'),
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        audioAttributesUsage: AudioAttributesUsage.alarm,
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
      } catch (_) {
        // Ignore if user denied notification permissions on Android
      }
    }
  }

  Future<void> cancelForTask(String taskId) async {
    if (Platform.isAndroid && _initialized) {
      await _plugin.cancel(notificationId(taskId));
    }
  }

  DateTime? _focusEnd;
  String _focusMessage = '';
  static const _focusId = 0x7fffffff;
  static const _rolloverId = 0x7ffffffd;
  static const rolloverPayload = 'nightly_alarm_rollover';

  bool get nightlyRolloverEnabled =>
      _prefs?.getBool(NightlyAlarmService.prefEnabled) ?? true;
  int get nightlyRolloverHour => NightlyAlarmService.rolloverHourOf(_prefs);
  int get nightlyRolloverMinute => NightlyAlarmService.rolloverMinuteOf(_prefs);
  String get nightlyRolloverTimeLabel => NightlyAlarmService.formatTime(
        nightlyRolloverHour,
        nightlyRolloverMinute,
      );

  bool consumePendingRolloverLaunch() {
    if (!_pendingRolloverLaunch) return false;
    _pendingRolloverLaunch = false;
    return true;
  }

  Future<void> setNightlyRolloverEnabled(bool enabled) async {
    await _prefs?.setBool(NightlyAlarmService.prefEnabled, enabled);
    if (!Platform.isAndroid || !_initialized) return;
    await _plugin.cancel(_rolloverId);
  }

  Future<void> setNightlyRolloverTime(int hour, int minute) async {
    final h = hour.clamp(0, 23);
    final m = minute.clamp(0, 59);
    await _prefs?.setInt(NightlyAlarmService.prefRolloverHour, h);
    await _prefs?.setInt(NightlyAlarmService.prefRolloverMinute, m);
    if (!Platform.isAndroid || !_initialized) return;
    await _plugin.cancel(_rolloverId);
  }

  Future<bool> canDrawOverlays() async {
    if (!Platform.isAndroid) return false;
    try {
      return await const MethodChannel('onschedule/widget')
              .invokeMethod<bool>('canDrawOverlays') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openOverlaySettings() async {
    if (!Platform.isAndroid) return false;
    try {
      return await const MethodChannel('onschedule/widget')
              .invokeMethod<bool>('openOverlaySettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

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

  Future<void> configureNativeNightlyRollover({
    required bool enabled,
    required int hour,
    required int minute,
    required List<ManagedAlarm> upcomingTasks,
    List<ManagedAlarm>? managed,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await const MethodChannel('onschedule/widget')
          .invokeMethod<bool>('configureNightlyRollover', {
        'enabled': enabled,
        'hour': hour,
        'minute': minute,
        'tasks': upcomingTasks.map((e) => e.toJson()).toList(),
        if (managed != null) 'managed': managed.map((e) => e.toJson()).toList(),
      });
    } catch (e) {
      debugPrint('configureNightlyRollover: $e');
    }
  }

  Future<({List<ManagedAlarm> managed, String lastDate, String lastSummary})?>
      getNativeNightlyRolloverStatus() async {
    if (!Platform.isAndroid) return null;
    try {
      final res = await const MethodChannel('onschedule/widget')
          .invokeMapMethod<String, dynamic>('getNightlyRolloverStatus');
      if (res == null) return null;
      final rawList = res['managed'] as List? ?? const [];
      final managed = rawList
          .whereType<Map>()
          .map((e) => ManagedAlarm.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      return (
        managed: managed,
        lastDate: res['lastDate'] as String? ?? '',
        lastSummary: res['lastSummary'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> scheduleNightlyRollover() async {
    // Native AlarmManager (NightlyRolloverReceiver) handles scheduling directly;
    // ensure any legacy local notification trigger is cleared to avoid duplicates.
    if (!Platform.isAndroid || !_initialized) return;
    await _plugin.cancel(_rolloverId);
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
                  'focus_timer', tr('番茄钟', 'Focus'),
                  importance: Importance.high, priority: Priority.high)),
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime));
    } catch (e) {
      debugPrint('番茄钟通知未能设置：$e');
    }
  }

  Future<void> rescheduleAll(List<TaskItem> tasks) async {
    if (!Platform.isAndroid || !_initialized) return;
    await _plugin.cancelAll();
    if (_focusEnd != null) await scheduleFocus(_focusEnd, _focusMessage);
    if (nightlyRolloverEnabled) await scheduleNightlyRollover();
    for (final task in tasks) {
      if (effectiveTime(task) != null) {
        await scheduleForTask(task);
      }
    }
  }

  static String alarmLabel(TaskItem task) =>
      NightlyAlarmService.formatLabel(task);

  Future<({bool ok, String? error})> dismissAndroidSystemAlarm({
    required String message,
  }) async {
    if (!Platform.isAndroid) {
      return (ok: false, error: tr('仅支持 Android 手机端', 'Android only'));
    }
    try {
      final result = await const MethodChannel('onschedule/widget')
          .invokeMapMethod<String, dynamic>('dismissSystemAlarm', {
        'message': message.trim(),
      });
      if (result?['ok'] == true) {
        return (ok: true, error: null);
      }
      return (
        ok: false,
        error: result?['error'] as String? ??
            tr('无法清理系统闹钟', 'Could not dismiss system alarm'),
      );
    } on PlatformException catch (e) {
      return (ok: false, error: e.message ?? e.code);
    } on MissingPluginException {
      return (
        ok: false,
        error: tr('当前版本不支持清理系统闹钟', 'Clock dismiss bridge unavailable'),
      );
    }
  }

  Future<({bool ok, String? error})> setAndroidSystemAlarm({
    required DateTime when,
    required String message,
    bool skipUi = true,
  }) async {
    if (!Platform.isAndroid) {
      return (ok: false, error: tr('仅支持 Android 手机端', 'Android only'));
    }
    final local = when.toLocal();
    try {
      final result = await const MethodChannel('onschedule/widget')
          .invokeMapMethod<String, dynamic>('setSystemAlarm', {
        'hour': local.hour,
        'minute': local.minute,
        'message': message.trim(),
        'skipUi': skipUi,
      });
      if (result?['ok'] == true) {
        return (ok: true, error: null);
      }
      return (
        ok: false,
        error: result?['error'] as String? ??
            tr('无法调用系统闹钟', 'Could not open system clock'),
      );
    } on PlatformException catch (e) {
      return (ok: false, error: e.message ?? e.code);
    } on MissingPluginException {
      return (ok: false, error: tr('当前版本不支持系统闹钟桥接', 'Clock bridge unavailable'));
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
  }) {
    _desktopTimer?.cancel();
    if (Platform.isAndroid) return;
    _desktopTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      final now = DateTime.now();
      final pending = <TaskItem>[];
      final today = DateTime(now.year, now.month, now.day);
      for (final task in getTasks()) {
        final target = effectiveTime(task);
        if (target == null || target.isAfter(now)) continue;

        if (now.difference(target).inMinutes > 2 &&
            !(Platform.isWindows && !target.isBefore(today))) {
          continue;
        }
        final key = '${target.millisecondsSinceEpoch}_${task.id}';
        if (_firedKeys.add(key)) pending.add(task);
      }
      if (pending.isEmpty) return;
      _firedKeys.removeWhere((key) =>
          (int.tryParse(key.split('_').first) ?? 0) <
          today.subtract(const Duration(days: 1)).millisecondsSinceEpoch);
      unawaited(_prefs?.setStringList('remindersSent', _firedKeys.toList()));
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
                : pending.take(4).map((t) => t.title).join('、')));
      }
      onReminderTriggered(pending);
    });
  }

  void dispose() {
    _desktopTimer?.cancel();
  }
}
