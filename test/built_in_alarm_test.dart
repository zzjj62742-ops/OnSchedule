import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/services/built_in_alarm_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final created = DateTime.utc(2026, 12, 25);

  test('reconcileWindow keeps only [today 00:00, tomorrow 24:00) and keeps passed uncompleted today alarm as fired', () {
    final now = DateTime(2026, 12, 30, 14, 0);
    final tasks = [
      TaskItem(
        id: 'today-past',
        listId: 'inbox',
        title: '早上已过',
        reminderAt: DateTime(2026, 12, 30, 9, 0).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
      TaskItem(
        id: 'today-future',
        listId: 'inbox',
        title: '下午会议',
        reminderAt: DateTime(2026, 12, 30, 16, 0).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
      TaskItem(
        id: 'tomorrow',
        listId: 'inbox',
        title: '明天复习',
        reminderAt: DateTime(2026, 12, 31, 8, 30).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
      TaskItem(
        id: 'after-tomorrow',
        listId: 'inbox',
        title: '后天任务',
        reminderAt: DateTime(2027, 1, 1, 10, 0).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
      TaskItem(
        id: 'date-only',
        listId: 'inbox',
        title: '无提醒仅日期',
        dueDate: DateTime(2026, 12, 30, 23, 59).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
      TaskItem(
        id: 'done-today',
        listId: 'inbox',
        title: '已完成',
        isCompleted: true,
        reminderAt: DateTime(2026, 12, 30, 18, 0).toUtc(),
        createdAt: created,
        updatedAt: created,
      ),
    ];

    final existing = [
      BuiltInAlarmEntry(
        id: 'yesterday',
        source: AlarmSource.task,
        title: '昨天旧闹钟',
        date: '2026-12-29',
        hour: 9,
        minute: 0,
        triggerAtMs: DateTime(2026, 12, 29, 9, 0).millisecondsSinceEpoch,
      ),
      BuiltInAlarmEntry(
        id: 'today-past',
        source: AlarmSource.task,
        title: '早上已过',
        date: '2026-12-30',
        hour: 9,
        minute: 0,
        triggerAtMs: DateTime(2026, 12, 30, 9, 0).millisecondsSinceEpoch,
      ),
      BuiltInAlarmEntry(
        id: 'today-future',
        source: AlarmSource.task,
        title: '下午会议旧时间',
        date: '2026-12-30',
        hour: 15,
        minute: 0,
        triggerAtMs: DateTime(2026, 12, 30, 15, 0).millisecondsSinceEpoch,
      ),
      BuiltInAlarmEntry(
        id: 'done-today',
        source: AlarmSource.task,
        title: '已完成',
        date: '2026-12-30',
        hour: 18,
        minute: 0,
        triggerAtMs: DateTime(2026, 12, 30, 18, 0).millisecondsSinceEpoch,
      ),
    ];

    final plan = BuiltInAlarmService.reconcileWindow(
      now: now,
      tasks: tasks,
      courseCandidates: const [],
      existing: existing,
      taskAlarmEnabled: true,
      courseAlarmEnabled: true,
    );

    expect(
      plan.toCancel.map((e) => e.id).toSet(),
      {'yesterday', 'today-future', 'done-today'},
    );
    expect(plan.toSchedule.map((e) => e.id), ['today-future', 'tomorrow']);
    expect(plan.windowEntries.map((e) => e.id), ['today-past', 'today-future', 'tomorrow']);
    expect(
      plan.windowEntries.firstWhere((e) => e.id == 'today-past').status,
      AlarmStatus.fired,
    );
  });

  test('independent task and course switches control eligibility', () {
    final now = DateTime(2026, 12, 30, 8, 0);
    final task = TaskItem(
      id: 't1',
      listId: 'inbox',
      title: '任务',
      reminderAt: DateTime(2026, 12, 30, 10, 0).toUtc(),
      createdAt: created,
      updatedAt: created,
    );
    final course = BuiltInAlarmEntry(
      id: 'course_c1_2026-12-30',
      source: AlarmSource.course,
      title: '高等数学',
      date: '2026-12-30',
      hour: 9,
      minute: 45,
      triggerAtMs: DateTime(2026, 12, 30, 9, 45).millisecondsSinceEpoch,
    );

    final onlyCourse = BuiltInAlarmService.reconcileWindow(
      now: now,
      tasks: [task],
      courseCandidates: [course],
      existing: const [],
      taskAlarmEnabled: false,
      courseAlarmEnabled: true,
    );
    expect(onlyCourse.toSchedule.map((e) => e.id), ['course_c1_2026-12-30']);

    final onlyTask = BuiltInAlarmService.reconcileWindow(
      now: now,
      tasks: [task],
      courseCandidates: [course],
      existing: const [],
      taskAlarmEnabled: true,
      courseAlarmEnabled: false,
    );
    expect(onlyTask.toSchedule.map((e) => e.id), ['t1']);
  });

  test('badgeForTask reports accurate alarm state', () {
    final now = DateTime(2026, 12, 30, 10, 0);
    final activeTask = TaskItem(
      id: 'a',
      listId: 'inbox',
      title: '开会',
      reminderAt: DateTime(2026, 12, 30, 15, 0).toUtc(),
      createdAt: created,
      updatedAt: created,
    );
    final futureTask = TaskItem(
      id: 'f',
      listId: 'inbox',
      title: '下周出差',
      reminderAt: DateTime(2027, 1, 5, 9, 0).toUtc(),
      createdAt: created,
      updatedAt: created,
    );
    final entries = [
      BuiltInAlarmEntry(
        id: 'a',
        source: AlarmSource.task,
        title: '开会',
        date: '2026-12-30',
        hour: 15,
        minute: 0,
        triggerAtMs: DateTime(2026, 12, 30, 15, 0).millisecondsSinceEpoch,
      ),
    ];

    expect(
      BuiltInAlarmService.badgeForTask(
        task: activeTask,
        now: now,
        taskAlarmEnabled: true,
        canScheduleExact: true,
        windowEntries: entries,
      ),
      TaskAlarmBadgeState.activeScheduled,
    );
    expect(
      BuiltInAlarmService.badgeForTask(
        task: activeTask,
        now: now,
        taskAlarmEnabled: true,
        canScheduleExact: false,
        windowEntries: entries,
      ),
      TaskAlarmBadgeState.missingPermission,
    );
    expect(
      BuiltInAlarmService.badgeForTask(
        task: futureTask,
        now: now,
        taskAlarmEnabled: true,
        canScheduleExact: true,
        windowEntries: entries,
      ),
      TaskAlarmBadgeState.pendingFutureWindow,
    );
  });

  test('registry persists and reloads cleanly', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final entry = BuiltInAlarmEntry(
      id: 't1',
      source: AlarmSource.task,
      title: '取快递',
      date: '2026-12-30',
      hour: 18,
      minute: 0,
      triggerAtMs: DateTime(2026, 12, 30, 18, 0).millisecondsSinceEpoch,
    );
    await BuiltInAlarmService.saveRegistry(prefs, [entry]);
    final loaded = BuiltInAlarmService.loadRegistry(prefs);
    expect(loaded.length, 1);
    expect(loaded.single.formattedTime, '18:00');
  });
}
