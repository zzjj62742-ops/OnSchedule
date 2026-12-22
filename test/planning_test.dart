import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/planning.dart';
import 'package:onschedule/widgets/task_motion.dart';

void main() {
  test('evening date-only entry preserves explicit times', () {
    final now = DateTime(2026, 12, 22, 23, 59, 30);
    final due = parseTask('今天 读书', now).due!;
    expect(due.isAfter(now), isTrue);
    expect(isDateOnlyDue(due.toUtc()), isTrue);
    expect(parseTask('今天18:00 读书', now).due, DateTime(2026, 12, 22, 18));
  });
  final now = DateTime(2026, 12, 31, 10);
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
