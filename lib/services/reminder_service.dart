import 'dart:async';
import 'package:flutter/foundation.dart';
import 'dart:convert';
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
  final Set<String> _firedKeys = {};

  Future<void> init() async {
    if (_initialized) return;
    try {
      tz_data.initializeTimeZones();
      _configureLocalTimeZone();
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
      } catch (_) {
        // Never crash app startup if notification init fails on an Android OEM ROM
      }
    }

    _initialized = true;
  }

  void _configureLocalTimeZone() {
    final now = DateTime.now();
    final offsetMs = now.timeZoneOffset.inMilliseconds;
    final tzName = now.timeZoneName;

    // Prefer Asia/Shanghai for UTC+8 Chinese locale / CST
    if (offsetMs == 8 * 3600 * 1000 &&
        (tzName == 'CST' ||
            tzName.contains('中国') ||
            tzName.contains('China'))) {
      try {
        tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));
        return;
      } catch (_) {}
    }

    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == offsetMs) {
        tz.setLocalLocation(loc);
        return;
      }
    }
  }

  int _notificationId(String taskId) => taskId.hashCode & 0x7FFFFFFF;

  Future<void> scheduleForTask(TaskItem task) async {
    await cancelForTask(task.id);
    if (task.isCompleted ||
        task.isTrashed ||
        task.isDeleted ||
        task.reminderAt == null) {
      return;
    }

    final localTime = task.reminderAt!.toLocal();
    if (localTime.isBefore(DateTime.now())) return;

    if (Platform.isAndroid) {
      final scheduledDate = tz.TZDateTime.from(localTime, tz.local);
      const androidDetails = AndroidNotificationDetails(
        'tickflow_reminders',
        '任务提醒',
        channelDescription: '如期清单的任务到期提醒通知',
        importance: Importance.max,
        priority: Priority.high,
      );
      const details = NotificationDetails(android: androidDetails);

      try {
        await _plugin.zonedSchedule(
          _notificationId(task.id),
          task.title,
          task.notes.isNotEmpty ? task.notes : '任务到期提醒',
          scheduledDate,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (_) {
        // Ignore if user denied notification permissions on Android
      }
    }
  }

  Future<void> cancelForTask(String taskId) async {
    if (Platform.isAndroid && _initialized) {
      await _plugin.cancel(_notificationId(taskId));
    }
  }

  DateTime? _focusEnd;
  String _focusMessage = '';
  static const _focusId = 0x7fffffff;
  Future<void> scheduleFocus(DateTime? end, String message) async {
    if (!Platform.isAndroid || !_initialized) return;
    _focusEnd = end;
    _focusMessage = message;
    try {
      await _plugin.cancel(_focusId);
      if (end == null || _focusEnd != end || !end.isAfter(DateTime.now())) {
        return;
      }
      await _plugin.zonedSchedule(
          _focusId,
          '如期清单 · 番茄钟',
          message,
          tz.TZDateTime.from(end, tz.local),
          const NotificationDetails(
              android: AndroidNotificationDetails('focus_timer', '番茄钟',
                  importance: Importance.high, priority: Priority.high)),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime);
    } catch (e) {
      debugPrint('番茄钟通知未能设置：$e');
    }
  }

  Future<void> rescheduleAll(List<TaskItem> tasks) async {
    if (!Platform.isAndroid || !_initialized) return;
    await _plugin.cancelAll();
    if (_focusEnd != null) await scheduleFocus(_focusEnd, _focusMessage);
    for (final task in tasks) {
      if (!task.isCompleted &&
          !task.isTrashed &&
          !task.isDeleted &&
          task.reminderAt != null) {
        await scheduleForTask(task);
      }
    }
  }

  Future<void> showWindowsToast(String title, String body) async {
    if (!Platform.isWindows) return;
    String xmlEscape(String s) => s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');

    final safeTitle = xmlEscape(title.trim().isEmpty ? '如期清单提醒' : title.trim());
    final safeBody =
        xmlEscape(body.trim().isEmpty ? '您有一条待办任务到期提醒' : body.trim());
    final toastXml =
        "<toast><visual><binding template='ToastGeneric'><text>$safeTitle</text><text>$safeBody</text></binding></visual><audio src='ms-winsoundevent:Notification.Reminder'/></toast>";
    final toastXmlB64 = base64Encode(utf8.encode(toastXml));

    const psScript = r'''
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
$xmlStr = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($env:TICKFLOW_TOAST_XML_B64))
$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
$xml.LoadXml($xmlStr)
$toast = New-Object Windows.UI.Notifications.ToastNotification $xml
$notifier = [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe')
$notifier.Show($toast)
''';

    try {
      await Process.run(
        'powershell',
        ['-NoProfile', '-WindowStyle', 'Hidden', '-Command', psScript],
        environment: {'TICKFLOW_TOAST_XML_B64': toastXmlB64},
      );
    } catch (_) {
      // Ignore if Windows toast service is unavailable
    }
  }

  void startForegroundWatcher({
    required List<TaskItem> Function() getTasks,
    required void Function(TaskItem task) onReminderTriggered,
  }) {
    _desktopTimer?.cancel();
    _desktopTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      final now = DateTime.now();
      for (final task in getTasks()) {
        if (task.isCompleted ||
            task.isTrashed ||
            task.isDeleted ||
            task.reminderAt == null) {
          continue;
        }
        final target = task.reminderAt!.toLocal();
        final diff = now.difference(target);
        final key = '${task.id}_${target.millisecondsSinceEpoch}';
        if (diff.inSeconds >= 0 &&
            diff.inMinutes <= 2 &&
            !_firedKeys.contains(key)) {
          _firedKeys.add(key);
          if (Platform.isWindows) {
            unawaited(showWindowsToast('任务提醒：${task.title}', task.notes));
          }
          onReminderTriggered(task);
        }
      }
    });
  }

  void dispose() {
    _desktopTimer?.cancel();
  }
}
