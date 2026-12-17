import 'task_item.dart';

class DayReview {
  final done = <TaskItem>[];
  final pending = <TaskItem>[];
  int get total => done.length + pending.length;
  DayReview(Iterable<TaskItem> tasks, DateTime now) {
    final start = DateTime(now.year, now.month, now.day);
    final end = DateTime(now.year, now.month, now.day + 1);
    for (final t in tasks) {
      if (t.isDeleted || t.isTrashed) continue;
      if (t.isCompleted) {
        final at = t.completedAt;
        if (at != null && !at.isBefore(start) && at.isBefore(end)) done.add(t);
      } else if (t.dueDate?.isBefore(end) == true) {
        pending.add(t);
      }
    }
  }
}

TaskItem postponeTo(TaskItem task, DateTime now, int days) {
  final due = task.dueDate?.toLocal();
  final target = DateTime(
      now.year, now.month, now.day + days, due?.hour ?? 18, due?.minute ?? 0);
  final reminder = task.reminderAt;
  return task.copyWith(
      dueDate: target.toUtc(),
      reminderAt: reminder == null
          ? null
          : target.subtract((due ?? reminder).difference(reminder)).toUtc());
}

typedef ParsedTask = ({String title, DateTime? due, DateTime? reminder});

ParsedTask parseTask(String input, DateTime now) {
  final raw = input.trim();
  final plain = (title: raw, due: null, reminder: null);
  final match = RegExp(
          r'^(今天|明天|后天|下周[一二三四五六日天]|周[一二三四五六日天])?\s*(凌晨|早上|上午|中午|下午|晚上)?\s*(?:(\d{1,2}|[一二两三四五六七八九十]{1,2})(?:[:：](\d{2})|[点时](半|\d{1,2}分?)?))?\s*')
      .firstMatch(raw)!;
  final day = match[1], period = match[2], hour = match[3];
  final title = raw.substring(match.end).trim();
  if (title.isEmpty ||
      (day == null && hour == null) ||
      (period != null && hour == null) ||
      title.startsWith('分') ||
      RegExp(r'^\d').hasMatch(title) && hour != null) {
    return plain;
  }
  int offset = day == '后天'
      ? 2
      : day == '明天'
          ? 1
          : 0;
  if (day != null && day.contains('周')) {
    final weekday =
        '一二三四五六日'.indexOf(day.replaceAll('天', '日').split('周').last) + 1;
    offset = weekday - now.weekday;
    if (day.startsWith('下') || offset < 0) offset += 7;
  }
  const numbers = [
    '零',
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '七',
    '八',
    '九',
    '十',
    '十一',
    '十二'
  ];
  var h = hour == null
      ? 18
      : int.tryParse(hour) ?? numbers.indexOf(hour.replaceAll('两', '二'));
  final minute = match[4] ?? match[5] ?? '0';
  final m = minute == '半' ? 30 : int.parse(minute.replaceAll('分', ''));
  if (h < 0 || h > 23 || m > 59) return plain;
  if (['下午', '晚上', '中午'].contains(period) &&
      h < 12 &&
      !(period == '中午' && h >= 10)) {
    h += 12;
  }
  if (period == '凌晨' && h == 12) h = 0;
  var due = DateTime(now.year, now.month, now.day + offset, h, m);
  if (day == null && !due.isAfter(now)) {
    due = DateTime(now.year, now.month, now.day + 1, h, m);
  }
  return (
    title: title,
    due: due,
    reminder: hour != null && due.isAfter(now) ? due : null
  );
}
