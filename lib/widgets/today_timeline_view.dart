import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../language.dart';
import '../models/planning.dart';
import '../models/task_item.dart';
import '../state/app_controller.dart';
import 'priority_color.dart';

class TodayTimelineView extends StatelessWidget {
  final AppController controller;
  final List<TaskItem> tasks;
  final ValueChanged<TaskItem> onOpenTask;
  final Future<void> Function(DateTime slotTime) onAddAtSlot;

  const TodayTimelineView({
    super.key,
    required this.controller,
    required this.tasks,
    required this.onOpenTask,
    required this.onAddAtSlot,
  });

  int? _parseHourMinute(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0].trim());
    final m = int.tryParse(parts[1].trim());
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final allDayTasks = <TaskItem>[];
    final timedTasks = <TaskItem>[];
    var minHour = 7;
    var maxHour = 23;

    for (final t in tasks) {
      final d = t.dueDate?.toLocal();
      if (d == null || isDateOnlyDue(d)) {
        allDayTasks.add(t);
      } else {
        timedTasks.add(t);
        if (d.hour < minHour) minHour = d.hour;
        if (d.hour > maxHour) maxHour = d.hour;
      }
    }

    final courses = controller.coursesForDate(now);
    final sectionTimes = controller.courseSemester.sectionTimes;
    final courseBlocks = <({String name, String loc, int startMin, int endMin, Color color})>[];
    for (final c in courses) {
      final startTime = sectionTimes[c.startSection]?.start ?? '';
      final endTime = sectionTimes[c.endSection]?.end ?? '';
      final sm = _parseHourMinute(startTime);
      final em = _parseHourMinute(endTime);
      if (sm != null && em != null && em > sm) {
        if (sm ~/ 60 < minHour) minHour = sm ~/ 60;
        if ((em + 59) ~/ 60 > maxHour) maxHour = (em + 59) ~/ 60;
        courseBlocks.add((
          name: c.name,
          loc: c.location,
          startMin: sm,
          endMin: em,
          color: Color(c.colorValue),
        ));
      }
    }
    maxHour = maxHour.clamp(minHour + 1, 23);
    minHour = minHour.clamp(0, maxHour - 1);

    const hourHeight = 62.0;
    final totalHeight = (maxHour - minHour + 1) * hourHeight;
    final nowMin = now.hour * 60 + now.minute;
    final showNowLine = nowMin >= minHour * 60 && nowMin <= (maxHour + 1) * 60;

    return Column(
      children: [
        if (allDayTasks.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              border: Border(
                bottom: BorderSide(color: cs.outlineVariant.withAlpha(70)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('全天待办 (${allDayTasks.length})', 'All-day (${allDayTasks.length})'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in allDayTasks)
                      ActionChip(
                        avatar: Icon(
                          t.isCompleted
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked,
                          size: 16,
                          color: t.priority == TaskPriority.none
                              ? cs.primary
                              : t.priority.color,
                        ),
                        label: Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        onPressed: () => onOpenTask(t),
                      ),
                  ],
                ),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 10, 14, 84),
            child: SizedBox(
              height: totalHeight,
              child: Stack(
                children: [
                  // Hour grid lines & tappable empty slots
                  for (var h = minHour; h <= maxHour; h++)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: (h - minHour) * hourHeight,
                      height: hourHeight,
                      child: InkWell(
                        onTap: () => onAddAtSlot(
                          DateTime(now.year, now.month, now.day, h, 0),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 48,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  '${h.toString().padLeft(2, '0')}:00',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: cs.onSurfaceVariant.withAlpha(180),
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border(
                                    top: BorderSide(
                                      color: cs.outlineVariant.withAlpha(85),
                                      width: 0.7,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Course blocks
                  for (final cb in courseBlocks)
                    Positioned(
                      left: 54,
                      right: 4,
                      top: (cb.startMin - minHour * 60) / 60.0 * hourHeight,
                      height: ((cb.endMin - cb.startMin) / 60.0 * hourHeight)
                          .clamp(28.0, totalHeight),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: cb.color.withAlpha(38),
                          borderRadius: BorderRadius.circular(10),
                          border: Border(
                            left: BorderSide(color: cb.color, width: 3),
                          ),
                        ),
                        child: Text(
                          cb.loc.isEmpty ? cb.name : '${cb.name} · ${cb.loc}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cb.color,
                          ),
                        ),
                      ),
                    ),
                  // Timed tasks
                  for (final t in timedTasks)
                    Positioned(
                      left: 54,
                      right: 4,
                      top: ((t.dueDate!.toLocal().hour * 60 +
                                  t.dueDate!.toLocal().minute) -
                              minHour * 60) /
                          60.0 *
                          hourHeight,
                      child: Material(
                        color: cs.surfaceContainerLowest,
                        elevation: 0.8,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => onOpenTask(t),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border(
                                left: BorderSide(
                                  color: t.priority == TaskPriority.none
                                      ? cs.primary
                                      : t.priority.color,
                                  width: 3.2,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                InkWell(
                                  onTap: () =>
                                      controller.toggleTaskCompleted(t),
                                  child: Icon(
                                    t.isCompleted
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked,
                                    size: 18,
                                    color: t.priority == TaskPriority.none
                                        ? cs.primary
                                        : t.priority.color,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  DateFormat('HH:mm')
                                      .format(t.dueDate!.toLocal()),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: t.isOverdue
                                        ? cs.error
                                        : cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Current time indicator
                  if (showNowLine)
                    Positioned(
                      left: 46,
                      right: 0,
                      top: (nowMin - minHour * 60) / 60.0 * hourHeight,
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: cs.error,
                              shape: BoxShape.circle,
                            ),
                          ),
                          Expanded(
                            child: Container(height: 1.6, color: cs.error),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
