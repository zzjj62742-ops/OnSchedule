import '../models/planning.dart';
import 'priority_color.dart';
import 'package:onschedule/language.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task_item.dart';
import '../models/task_list.dart';
import '../services/built_in_alarm_service.dart';

class TaskTile extends StatelessWidget {
  final TaskItem task;
  final TaskList? list;
  final int subtaskCount;
  final int completedSubtaskCount;
  final int attachmentCount;
  final bool isSelected;
  final bool isMultiSelectMode;
  final bool isCheckedForBatch;
  final bool showCompleteButton;
  final bool isCompleting;
  final TaskAlarmBadgeState alarmBadge;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final void Function(TapDownDetails details)? onSecondaryTapDown;

  const TaskTile({
    super.key,
    required this.task,
    required this.list,
    required this.subtaskCount,
    required this.completedSubtaskCount,
    required this.attachmentCount,
    required this.isSelected,
    this.isMultiSelectMode = false,
    this.isCheckedForBatch = false,
    this.showCompleteButton = true,
    this.isCompleting = false,
    this.alarmBadge = TaskAlarmBadgeState.none,
    required this.onToggle,
    required this.onTap,
    this.onSecondaryTapDown,
  });

  String _formatDueDate(DateTime utcDate) {
    final local = utcDate.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(local.year, local.month, local.day);
    final diff = target.difference(today).inDays;

    final hasTime = !isDateOnlyDue(local);
    final timeStr = hasTime ? ' ${DateFormat('HH:mm').format(local)}' : '';

    if (diff == 0) return tr('今天$timeStr', 'Today$timeStr');
    if (diff == 1) return tr('明天$timeStr', 'Tomorrow$timeStr');
    if (diff == -1) return tr('昨天$timeStr', 'Yesterday$timeStr');
    if (local.year == now.year) {
      return tr('${DateFormat('M月d日').format(local)}$timeStr',
          '${DateFormat('MMM d').format(local)}$timeStr');
    }
    return '${DateFormat('yyyy/M/d').format(local)}$timeStr';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final isHighlighted = isSelected || isCheckedForBatch;
    final completed = isCompleting || task.isCompleted;

    final muted = cs.onSurfaceVariant.withAlpha(185);
    final due = task.dueDate ?? task.reminderAt;
    Widget mark(IconData icon, String label) =>
        Tooltip(message: label, child: Icon(icon, size: 15, color: muted));
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Material(
            color:
                isHighlighted ? cs.primary.withAlpha(28) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
                onTap: onTap,
                onSecondaryTapDown: onSecondaryTapDown,
                hoverColor: cs.primary.withAlpha(12),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                    padding: const EdgeInsets.fromLTRB(5, 9, 10, 9),
                    decoration: BoxDecoration(
                        border: Border(
                            bottom: BorderSide(
                                color: cs.outlineVariant.withAlpha(60),
                                width: 0.6))),
                    child: Row(children: [
                      if (isMultiSelectMode)
                        Checkbox(
                            value: isCheckedForBatch,
                            onChanged: (_) => onTap())
                      else if (showCompleteButton)
                        _CompleteCheckBox(
                            isCompleted: completed,
                            priority: task.priority,
                            onToggle: onToggle),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(task.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                    fontSize: 15,
                                    height: 1.4,
                                    color: completed ? muted : cs.onSurface,
                                    decoration: completed
                                        ? TextDecoration.lineThrough
                                        : TextDecoration.none)),
                            const SizedBox(height: 3),
                            Wrap(
                                spacing: 7,
                                runSpacing: 3,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (list != null)
                                    Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.circle,
                                              size: 7,
                                              color: list!.tint(context)),
                                          const SizedBox(width: 5),
                                          Flexible(
                                              child: Text(list!.displayName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                      fontSize: 12,
                                                      color: muted)))
                                        ]),
                                  if (task.isPinned)
                                    mark(Icons.push_pin_rounded,
                                        tr('置顶', 'Pinned')),
                                  if (task.notes.trim().isNotEmpty)
                                    mark(
                                        Icons.notes_rounded, tr('备注', 'Notes')),
                                  if (task.reminderAt != null)
                                    switch (alarmBadge) {
                                      TaskAlarmBadgeState.activeScheduled =>
                                        Tooltip(
                                          message: tr('闹钟已生效', 'Alarm active'),
                                          child: Icon(Icons.alarm_on_rounded,
                                              size: 15, color: cs.primary),
                                        ),
                                      TaskAlarmBadgeState.snoozed => Tooltip(
                                          message: tr('稍后提醒中', 'Snoozed'),
                                          child: Icon(Icons.snooze_rounded,
                                              size: 15, color: cs.tertiary),
                                        ),
                                      TaskAlarmBadgeState.firedToday => Tooltip(
                                          message: tr('已响过', 'Fired'),
                                          child: Icon(Icons.alarm_off_rounded,
                                              size: 15, color: muted),
                                        ),
                                      TaskAlarmBadgeState.missingPermission =>
                                        Tooltip(
                                          message: tr('待授权精确闹钟',
                                              'Exact alarm permission needed'),
                                          child: Icon(Icons.alarm_rounded,
                                              size: 15, color: cs.error),
                                        ),
                                      TaskAlarmBadgeState.pendingFutureWindow =>
                                        mark(Icons.alarm_add_outlined,
                                            tr('届时自动设闹钟', 'Will arm automatically')),
                                      TaskAlarmBadgeState.none => mark(
                                          Icons.notifications_none_rounded,
                                          _formatDueDate(task.reminderAt!)),
                                    },
                                  if (task.repeatRule != RepeatRule.none)
                                    mark(Icons.repeat, task.repeatRule.label),
                                  if (attachmentCount > 0)
                                    mark(Icons.attach_file, '$attachmentCount'),
                                  if (subtaskCount > 0)
                                    Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          mark(Icons.checklist_rounded,
                                              tr('子任务', 'Subtasks')),
                                          Text(
                                              '$completedSubtaskCount/$subtaskCount',
                                              style: TextStyle(
                                                  fontSize: 12, color: muted))
                                        ]),
                                ])
                          ])),
                      if (due != null)
                        Flexible(
                            flex: 0,
                            child: Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Text(_formatDueDate(due),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: task.isOverdue
                                            ? cs.error
                                            : muted)))),
                    ])))));
  }
}

class _CompleteCheckBox extends StatefulWidget {
  final bool isCompleted;
  final TaskPriority priority;
  final VoidCallback onToggle;

  const _CompleteCheckBox({
    required this.isCompleted,
    required this.priority,
    required this.onToggle,
  });

  @override
  State<_CompleteCheckBox> createState() => _CompleteCheckBoxState();
}

class _CompleteCheckBoxState extends State<_CompleteCheckBox> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final completed = widget.isCompleted;
    final hasPriority = widget.priority != TaskPriority.none;
    final accentColor = hasPriority ? widget.priority.color : cs.primary;
    final idleBorderColor =
        hasPriority ? widget.priority.color : cs.outline.withAlpha(180);
    final idleFillColor =
        hasPriority ? widget.priority.color.withAlpha(22) : Colors.transparent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onToggle,
        behavior: HitTestBehavior.opaque,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
            child: Tooltip(
              message: completed
                  ? tr('标记为未完成', 'Mark incomplete')
                  : tr('标记为已完成', 'Mark complete'),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  color: completed
                      ? accentColor
                      : (_hovered
                          ? accentColor.withAlpha(hasPriority ? 44 : 24)
                          : idleFillColor),
                  border: Border.all(
                    color:
                        (completed || _hovered) ? accentColor : idleBorderColor,
                    width: 1.8,
                  ),
                ),
                child: completed
                    ? const Icon(
                        Icons.check,
                        size: 14,
                        color: Colors.white,
                      )
                    : (_hovered
                        ? Icon(
                            Icons.check,
                            size: 14,
                            color: accentColor.withAlpha(180),
                          )
                        : null),
              ),
            )),
      ),
    );
  }
}
