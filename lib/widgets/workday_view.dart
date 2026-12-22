import 'package:flutter/material.dart';
import '../language.dart';
import '../models/task_item.dart';
import '../models/workday.dart';
import '../state/app_controller.dart';

class WorkdayView extends StatefulWidget {
  const WorkdayView(
      {super.key, required this.ctrl, required this.tasks, required this.tile});
  final AppController ctrl;
  final List<TaskItem> tasks;
  final Widget Function(TaskItem) tile;
  @override
  State<WorkdayView> createState() => _WorkdayViewState();
}

class _WorkdayViewState extends State<WorkdayView> {
  final closed = {DayGroup.done, DayGroup.week, DayGroup.undated};
  bool saving = false;
  Future<void> move(List<TaskItem> rows, bool pick) async {
    if (saving) return;
    final now = DateTime.now();
    final day = pick
        ? await showDatePicker(
            context: context,
            initialDate: now,
            firstDate: now,
            lastDate: DateTime(now.year + 20))
        : now;
    if (!mounted || day == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final ctrl = widget.ctrl;
    void failed() => messenger.showSnackBar(SnackBar(
        content: Text(
            tr('改期未生效，请检查任务是否已变更', 'Could not move dates. Check for edits.'))));
    saving = true;
    try {
      final saved = await ctrl.changeDates(
          rows, [for (final t in rows) moveDeadline(t, day, DateTime.now())]);
      if (!messenger.mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text(tr(
                '已将 ${rows.length} 项改至 ${day.month} 月 ${day.day} 日',
                'Moved ${rows.length} tasks to ${day.month}/${day.day}')),
            action: SnackBarAction(
                label: tr('撤销', 'Undo'),
                onPressed: () async {
                  try {
                    await ctrl.changeDates(saved, rows);
                  } catch (_) {
                    if (messenger.mounted) failed();
                  }
                })));
    } catch (_) {
      if (messenger.mounted) failed();
    } finally {
      saving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final cs = Theme.of(context).colorScheme;
    final groups = {for (final g in DayGroup.values) g: <TaskItem>[]};
    for (final t in widget.tasks) {
      groups[dayGroup(t, now)]?.add(t);
    }
    final names = [
      tr('逾期', 'Overdue'),
      tr('今天', 'Today'),
      tr('未来 7 天', 'Next 7 days'),
      tr('无日期', 'No date'),
      tr('已完成', 'Completed')
    ];
    final items = <Object>[];
    for (final g in DayGroup.values) {
      if (groups[g]!.isEmpty) continue;
      items.add(g);
      if (!closed.contains(g)) items.addAll(groups[g]!);
    }
    return ListView.builder(
        padding: const EdgeInsets.only(bottom: 80),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final item = items[i];
          if (item is TaskItem) return widget.tile(item);
          final g = item as DayGroup;
          final rows = groups[g]!;
          final late = g == DayGroup.late;
          final color = late ? cs.error : cs.onSurface;
          return Padding(
              padding: const EdgeInsets.fromLTRB(8, 5, 8, 1),
              child: Row(children: [
                Expanded(
                    child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() {
                              if (!closed.remove(g)) closed.add(g);
                            }),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(children: [
                              Icon(
                                  closed.contains(g)
                                      ? Icons.chevron_right
                                      : Icons.expand_more,
                                  size: 19,
                                  color: color),
                              const SizedBox(width: 4),
                              Flexible(
                                  child: Text(names[g.index],
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: color,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600))),
                              const SizedBox(width: 7),
                              Text('${rows.length}',
                                  style: TextStyle(
                                      fontSize: 12, color: cs.onSurfaceVariant))
                            ])))),
                if (late) ...[
                  TextButton(
                      onPressed: () => move(rows, false),
                      child: Text(tr('全部顺延到今天', 'Move to today'))),
                  IconButton(
                      tooltip: tr('批量改期', 'Reschedule all'),
                      icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                      onPressed: () => move(rows, true))
                ],
              ]));
        });
  }
}
