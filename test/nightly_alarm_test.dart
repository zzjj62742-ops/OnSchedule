import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/services/nightly_alarm_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('formatLabel adds recognizable OnSchedule prefix and notes', () {
    final now = DateTime.utc(2026, 12, 25, 12, 0);
    final task = TaskItem(
      id: 't1',
      listId: 'inbox',
      title: '组会汇报',
      notes: '带 U 盘\n和 PPT',
      createdAt: now,
      updatedAt: now,
    );
    expect(NightlyAlarmService.formatLabel(task), '如期 · 组会汇报 · 带 U 盘 和 PPT');
  });

  test('nextRolloverTime targets 20:00 today before 20:00 and tomorrow after',
      () {
    expect(
      NightlyAlarmService.nextRolloverTime(DateTime(2026, 12, 25, 19, 59)),
      DateTime(2026, 12, 25, 20, 0),
    );
    expect(
      NightlyAlarmService.nextRolloverTime(DateTime(2026, 12, 25, 20, 0)),
      DateTime(2026, 12, 26, 20, 0),
    );
    expect(
      NightlyAlarmService.nextRolloverTime(
        DateTime(2026, 12, 25, 21, 0),
        hour: 22,
        minute: 30,
      ),
      DateTime(2026, 12, 25, 22, 30),
    );
    expect(
      NightlyAlarmService.nextRolloverTime(
        DateTime(2026, 12, 25, 22, 30),
        hour: 22,
        minute: 30,
      ),
      DateTime(2026, 12, 26, 22, 30),
    );
  });

  test('rollover time prefs default to 20:00 and clamp invalid values',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(NightlyAlarmService.rolloverHourOf(prefs), 20);
    expect(NightlyAlarmService.rolloverMinuteOf(prefs), 0);
    await prefs.setInt(NightlyAlarmService.prefRolloverHour, 22);
    await prefs.setInt(NightlyAlarmService.prefRolloverMinute, 15);
    expect(NightlyAlarmService.rolloverHourOf(prefs), 22);
    expect(NightlyAlarmService.rolloverMinuteOf(prefs), 15);
    expect(NightlyAlarmService.formatTime(22, 15), '22:15');
    await prefs.setInt(NightlyAlarmService.prefRolloverHour, 99);
    await prefs.setInt(NightlyAlarmService.prefRolloverMinute, -5);
    expect(NightlyAlarmService.rolloverHourOf(prefs), 20);
    expect(NightlyAlarmService.rolloverMinuteOf(prefs), 0);
  });

  test('planRollover dismisses stale alarms, keeps unchanged, sets new', () {
    final now = DateTime(2026, 12, 25, 20, 0);
    final created = DateTime.utc(2026, 12, 24);
    final tasks = [
      TaskItem(
        id: 'keep-me',
        listId: 'inbox',
        title: '晨会',
        reminderAt: DateTime(2026, 12, 26, 9, 0).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
      TaskItem(
        id: 'new-me',
        listId: 'inbox',
        title: '实验课',
        notes: '教学楼 302',
        reminderAt: DateTime(2026, 12, 26, 14, 30).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
      TaskItem(
        id: 'done-me',
        listId: 'inbox',
        title: '已完成',
        isCompleted: true,
        reminderAt: DateTime(2026, 12, 26, 16, 0).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
      TaskItem(
        id: 'later-me',
        listId: 'inbox',
        title: '后天的事',
        reminderAt: DateTime(2026, 12, 27, 10, 0).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
    ];

    final existing = [
      const ManagedAlarm(
        taskId: 'old-yesterday',
        date: '2026-12-25',
        hour: 8,
        minute: 30,
        message: '如期 · 昨天的闹钟',
      ),
      const ManagedAlarm(
        taskId: 'keep-me',
        date: '2026-12-26',
        hour: 9,
        minute: 0,
        message: '如期 · 晨会',
      ),
    ];

    final plan = NightlyAlarmService.planRollover(
      now: now,
      tasks: tasks,
      existing: existing,
      effectiveTimeOf: (t) => t.isCompleted ? null : t.reminderAt,
    );

    expect(plan.tomorrowKey, '2026-12-26');
    expect(plan.toDismiss.map((e) => e.taskId), ['old-yesterday']);
    expect(plan.keep.map((e) => e.taskId), ['keep-me']);
    expect(plan.toSet.map((e) => e.taskId), ['new-me']);
    expect(plan.toSet.single.message, '如期 · 实验课 · 教学楼 302');
  });

  test('registry persists and records manual alarms cleanly', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const a = ManagedAlarm(
      taskId: 't1',
      date: '2026-12-26',
      hour: 10,
      minute: 15,
      message: '如期 · 取快递',
    );
    await NightlyAlarmService.recordManualAlarm(prefs, a);
    await NightlyAlarmService.recordManualAlarm(prefs, a);
    final loaded = NightlyAlarmService.loadRegistry(prefs);
    expect(loaded.length, 1);
    expect(loaded.single.formattedTime, '10:15');
  });
}
