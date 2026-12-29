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
  final closed = {DayGroup.late, DayGroup.week, DayGroup.undated};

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
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() {
                    if (!closed.remove(g)) closed.add(g);
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Icon(
                          closed.contains(g)
                              ? Icons.chevron_right
                              : Icons.expand_more,
                          size: 19,
                          color: color,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            names[g.index],
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: color,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '${rows.length}',
                          style: TextStyle(
                            fontSize: 12,
                            color: late ? cs.error : cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
