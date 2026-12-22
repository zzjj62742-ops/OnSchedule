import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/models/task_list.dart';
import 'package:onschedule/models/workday.dart';
import 'package:onschedule/models/planning.dart';

void main() {
  final now = DateTime(2026, 12, 31, 16);
  TaskItem task(DateTime? due) => TaskItem(
      id: 't',
      title: 'T',
      listId: 'inbox',
      createdAt: now,
      updatedAt: now,
      dueDate: due);
  test('workday handles midnight, evening and the next seven calendar days',
      () {
    expect(dayGroup(task(DateTime(2026, 12, 31, 15)), now), DayGroup.late);
    expect(dayGroup(task(dateOnlyDue(now)), now), DayGroup.today);
    expect(dayGroup(task(DateTime(2026, 12, 31, 18)), now), DayGroup.today);
    expect(dayGroup(task(DateTime(2027, 1, 7, 23)), now), DayGroup.week);
    expect(dayGroup(task(DateTime(2027, 1, 8)), now), isNull);
    expect(dayGroup(task(null), now), DayGroup.undated);
    expect(
        dayGroup(task(null).copyWith(isCompleted: true, completedAt: now), now),
        DayGroup.done);
    expect(dayGroup(task(null).copyWith(isTrashed: true), now), isNull);
  });
  test('move to today avoids immediate overdue and future dates keep alarms',
      () {
    final t = task(DateTime(2026, 12, 30, 9))
        .copyWith(reminderAt: DateTime(2026, 12, 30, 8));
    expect(isDateOnlyDue(moveDeadline(t, now, now).dueDate!), isTrue);
    final next = moveDeadline(t, DateTime(2027), now);
    expect(next.dueDate!.toLocal(), DateTime(2027, 1, 1, 9));
    expect(next.reminderAt!.toLocal(), DateTime(2027, 1, 1, 8));
  });
  test('quick entry recognizes tags and honors chip removal', () {
    final lists = [
      TaskList(id: 'l', name: '工作', colorValue: 0, sortOrder: 0, updatedAt: now)
    ];
    const raw = '明天9点 会议 !1 #工作';
    final d = readEntry(raw, now, lists);
    expect(d.title, '会议');
    expect(d.list?.id, 'l');
    expect(d.priority, TaskPriority.high);
    expect(d.reminder, DateTime(2027, 1, 1, 9));
    final plain =
        readEntry(raw, now, lists, ignored: {'time', 'priority', 'list'});
    expect(plain.reminder, isNull);
    expect(plain.list, isNull);
    expect(plain.priority, TaskPriority.none);
    expect(isDateOnlyDue(plain.due!), isTrue);
    expect(
        readEntry('今天 阅读 #未知', now, lists, ignored: {'date'}).title, '阅读 #未知');
  });
}
