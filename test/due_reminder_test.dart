import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/services/reminder_service.dart';

void main() {
  final reminders = ReminderService.instance;
  final morning = DateTime(2031, 2, 4, 8);
  final created = DateTime(2031, 2, 3, 13);
  final due = DateTime(2031, 2, 4, 22);
  final task = TaskItem(
      id: 't',
      listId: 'inbox',
      title: '任务',
      createdAt: created.toUtc(),
      updatedAt: created.toUtc(),
      dueDate: due.toUtc());
  tearDown(() => reminders.defaultHour = 8);
  test('default morning uses local date and respects early deadlines', () {
    expect(reminders.effectiveTime(task), morning);
    final early = DateTime(2031, 2, 4, 6, 45);
    expect(
        reminders.effectiveTime(task.copyWith(dueDate: early.toUtc())), early);
    expect(
        reminders.effectiveTime(
            task.copyWith(createdAt: morning.add(const Duration(minutes: 10)))),
        due);
    reminders.defaultHour = 7;
    expect(reminders.effectiveTime(task), DateTime(2031, 2, 4, 7));
  });
  test('manual reminder replaces default even when fallback disabled', () {
    final manual = task.copyWith(reminderAt: created.toUtc());
    expect(reminders.effectiveTime(manual), created);
    reminders.defaultHour = -1;
    expect(reminders.effectiveTime(manual), created);
    expect(reminders.effectiveTime(task), isNull);
  });
  test('no automatic alert without an active deadline', () {
    for (final t in [
      task.copyWith(isCompleted: true),
      task.copyWith(isDeleted: true),
      task.copyWith(isTrashed: true),
      task.copyWith(clearDueDate: true)
    ]) {
      expect(reminders.effectiveTime(t), isNull);
    }
  });
}
