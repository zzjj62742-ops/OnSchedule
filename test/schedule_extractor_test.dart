import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/planning.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/services/schedule_extractor.dart';

void main() {
  final now = DateTime(2026, 12, 30, 10, 0);

  test('extracts structured single-event notice', () {
    const notice = '''
主题：期末组会汇报
时间：2027年1月5日 下午2:30
地点：主楼 302
备注：记得带 U 盘（重要）
''';
    final drafts = ScheduleExtractor.extractFromText(notice, now);
    expect(drafts.length, 1);
    expect(drafts.first.title, '期末组会汇报');
    expect(drafts.first.dueDate, DateTime(2027, 1, 5, 14, 30));
    expect(drafts.first.notes, contains('主楼 302'));
    expect(drafts.first.priority, TaskPriority.high);
  });

  test('extracts multi-line bulleted tasks with relative and explicit dates', () {
    const text = '''
1. 明天上午9点 提交实验报告
- 1月8日 打印开卷资料
• 整理书桌
''';
    final drafts = ScheduleExtractor.extractFromText(text, now);
    expect(drafts.length, 3);
    expect(drafts[0].dueDate, DateTime(2026, 12, 31, 9, 0));
    expect(drafts[0].title, contains('提交实验报告'));
    expect(isDateOnlyDue(drafts[1].dueDate!), isTrue);
    expect(drafts[1].dueDate!.month, 1);
    expect(drafts[1].dueDate!.day, 8);
    expect(drafts[2].dueDate, isNull);
    expect(drafts[2].title, '整理书桌');
  });
}
