import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tickflow/models/planning.dart';
import 'package:tickflow/models/task_item.dart';
import 'package:tickflow/widgets/daily_progress.dart';

void main() {
  final now = DateTime(2026, 12, 31, 10);
  final task = TaskItem(
      id: 'a',
      listId: 'x',
      title: '开会',
      createdAt: now,
      updatedAt: now,
      dueDate: now,
      reminderAt: now.subtract(const Duration(minutes: 15)));
  test('Chinese dates and clock times', () {
    final parsed = parseTask('明天下午3点开组会', now);
    expect(parsed.title, '开组会');
    expect(parsed.due, DateTime(2027, 1, 1, 15));
    expect(parsed.reminder, parsed.due);
    expect(parseTask('下周一晚上七点半 买书', now).due, DateTime(2027, 1, 4, 19, 30));
    expect(parseTask('今天09:00 散步', now).reminder, isNull);
    expect(parseTask('25:90 错误时间', now).due, isNull);
    expect(parseTask('明天', now).title, '明天');
  });
  test('postpone preserves reminder offset', () {
    final moved = postponeTo(task, now, 1);
    expect(moved.dueDate!.toLocal(), DateTime(2027, 1, 1, 10));
    expect(moved.reminderAt!.toLocal(), DateTime(2027, 1, 1, 9, 45));
  });
  testWidgets('review excludes future, deleted and trashed tasks',
      (tester) async {
    final day = DayReview([
      task,
      task.copyWith(isCompleted: true, completedAt: now),
      task.copyWith(isDeleted: true),
      task.copyWith(isTrashed: true),
      task.copyWith(dueDate: DateTime(2027))
    ], now);
    expect(day.total, 2);
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: DailyProgress(day))));
    await tester.tap(find.text('复盘'));
    await tester.pumpAndSettle();
    expect(find.text('开会'), findsNWidgets(2));
  });
  testWidgets('motion holds, then shrinks', (tester) async {
    Widget row(bool leaving) => MaterialApp(
        home: Align(
            child: TaskMotion(
                entering: false,
                leaving: leaving,
                child: const SizedBox(height: 80))));
    await tester.pumpWidget(row(false));
    await tester.pumpWidget(row(true));
    await tester.pump(const Duration(milliseconds: 520));
    expect(tester.getSize(find.byType(TaskMotion)).height, 80);
    await tester.pump(const Duration(milliseconds: 160));
    expect(tester.getSize(find.byType(TaskMotion)).height,
        inExclusiveRange(0, 80));
  });
}
