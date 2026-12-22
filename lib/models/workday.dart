import 'planning.dart';
import 'task_item.dart';
import 'task_list.dart';

enum DayGroup { late, today, week, undated, done }

DayGroup? dayGroup(TaskItem task, DateTime now) {
  if (task.isDeleted || task.isTrashed) return null;
  final start = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  if (task.isCompleted) {
    final at = task.completedAt?.toLocal();
    return at != null && !at.isBefore(start) && at.isBefore(tomorrow)
        ? DayGroup.done
        : null;
  }
  final date = task.dueDate?.toLocal();
  if (date == null) return DayGroup.undated;
  if (date.isBefore(now)) return DayGroup.late;
  if (date.isBefore(tomorrow)) {
    return DayGroup.today;
  }
  return date.isBefore(DateTime(now.year, now.month, now.day + 8))
      ? DayGroup.week
      : null;
}

TaskItem moveDeadline(TaskItem task, DateTime day, DateTime now) {
  final old = task.dueDate?.toLocal();
  var due = dateOnlyDue(day);
  if (old != null && !isDateOnlyDue(old)) {
    final timed = DateTime(day.year, day.month, day.day, old.hour, old.minute,
        old.second, old.millisecond);
    if (timed.isAfter(now)) due = timed;
  }
  final alarm = task.reminderAt;
  final moved =
      alarm == null || old == null || isDateOnlyDue(due) && !isDateOnlyDue(old)
          ? null
          : due.subtract(old.difference(alarm));
  final valid = moved != null && moved.isAfter(now);
  return task.copyWith(
      dueDate: due.toUtc(),
      reminderAt: valid ? moved.toUtc() : null,
      clearReminderAt: !valid);
}

typedef EntryDraft = ({
  String title,
  DateTime? due,
  DateTime? reminder,
  TaskPriority priority,
  TaskList? list
});
EntryDraft readEntry(String raw, DateTime now, List<TaskList> lists,
    {bool today = false, Set<String> ignored = const {}}) {
  TaskList? list;
  var priority = TaskPriority.none;
  final words = raw.trim().split(RegExp(r'\s+'));
  final keep = <String>[];
  for (final word in words) {
    if (RegExp(r'^![123]$').hasMatch(word) && priority == TaskPriority.none) {
      priority = TaskPriority.values[4 - int.parse(word[1])];
      continue;
    }
    if (word.startsWith('#') && list == null) {
      final matches = lists.where((l) => l.name == word.substring(1));
      if (matches.length == 1) {
        list = matches.single;
        continue;
      }
    }
    keep.add(word);
  }
  final parsed = parseTask(keep.join(' '), now);
  var due = parsed.due ?? (today ? dateOnlyDue(now) : null);
  if (ignored.contains('date')) due = null;
  if (ignored.contains('time') && due != null) due = dateOnlyDue(due);
  return (
    title: parsed.title,
    due: due,
    reminder: due == parsed.due ? parsed.reminder : null,
    priority: ignored.contains('priority') ? TaskPriority.none : priority,
    list: ignored.contains('list') ? null : list
  );
}
