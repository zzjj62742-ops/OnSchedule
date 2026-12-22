import 'priority_color.dart';
import 'package:onschedule/language.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task_item.dart';
import '../models/task_list.dart';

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

    final hasTime = local.hour != 0 || local.minute != 0;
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

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
      child: Material(
        color: isHighlighted
            ? Color.alphaBlend(cs.primary.withAlpha(22), cs.surface)
            : task.isOverdue
                ? Color.alphaBlend(
                    cs.error.withAlpha(18), cs.surfaceContainerLowest)
                : cs.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
                color: isHighlighted
                    ? cs.primary.withAlpha(145)
                    : cs.outlineVariant.withAlpha(185))),
        clipBehavior: Clip.antiAlias,
        child: GestureDetector(
          onSecondaryTapDown: onSecondaryTapDown,
          child: Stack(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(8),
                hoverColor: cs.onSurface.withAlpha(10),
                onTap: onTap,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (isMultiSelectMode)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Checkbox(
                            value: isCheckedForBatch,
                            onChanged: (_) => onTap(),
                            visualDensity: VisualDensity.compact,
                          ),
                        )
                      else if (!showCompleteButton)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Icon(
                            task.priority == TaskPriority.none
                                ? Icons.flag_outlined
                                : Icons.flag,
                            size: 18,
                            color: task.priority == TaskPriority.none
                                ? cs.outline.withAlpha(160)
                                : task.priority.color,
                          ),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (task.isPinned)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 5),
                                    child: Icon(
                                      Icons.push_pin,
                                      size: 14,
                                      color: cs.primary,
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    task.title,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      decoration: completed
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: completed
                                          ? cs.onSurface.withAlpha(110)
                                          : cs.onSurface,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (task.notes.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                task.notes.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurface.withAlpha(140),
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              runSpacing: 4,
                              children: [
                                // Column 1: List name (leftmost, aligned vertically)
                                if (list != null)
                                  SizedBox(
                                    width: 72,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.folder_rounded,
                                          size: 13,
                                          color: list!.color,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            list!.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color:
                                                  cs.onSurface.withAlpha(160),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                // Column 2: Time (bell replaces clock when reminder is set)
                                if (task.dueDate != null ||
                                    task.reminderAt != null)
                                  SizedBox(
                                    width: 114,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          task.reminderAt != null
                                              ? Icons
                                                  .notifications_active_outlined
                                              : Icons.schedule,
                                          size: 13,
                                          color: task.isOverdue
                                              ? Colors.redAccent
                                              : cs.primary,
                                        ),
                                        const SizedBox(width: 3),
                                        Flexible(
                                          child: Text(
                                            _formatDueDate(
                                              task.dueDate ?? task.reminderAt!,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: task.isOverdue
                                                  ? Colors.redAccent
                                                  : cs.primary,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                // Column 3: Attachment count (at the end, no middle gaps)
                                if (attachmentCount > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.attach_file,
                                          size: 13,
                                          color: cs.onSurface.withAlpha(150),
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          '$attachmentCount',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: cs.onSurface.withAlpha(150),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                // Optional trailing repeat / subtasks badges
                                if (task.repeatRule != RepeatRule.none)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.repeat,
                                          size: 13,
                                          color: cs.onSurface.withAlpha(150),
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          task.repeatRule.label,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: cs.onSurface.withAlpha(150),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (subtaskCount > 0)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.checklist_rounded,
                                        size: 13,
                                        color: cs.onSurface.withAlpha(150),
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        '$completedSubtaskCount/$subtaskCount',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: cs.onSurface.withAlpha(150),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!isMultiSelectMode && showCompleteButton)
                        Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: isCompleting ? 1 : 0),
                            duration: const Duration(milliseconds: 240),
                            builder: (_, t, child) => Transform.scale(
                              scale: isCompleting
                                  ? 1 + 0.16 * (1 - (2 * t - 1).abs())
                                  : 1,
                              child: child,
                            ),
                            child: _CompleteCheckBox(
                              isCompleted: completed,
                              priority: task.priority,
                              onToggle: onToggle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (isHighlighted)
                Positioned(
                  left: 0,
                  top: 8,
                  bottom: 8,
                  width: 3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: cs.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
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
                color: (completed || _hovered) ? accentColor : idleBorderColor,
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
        ),
      ),
    );
  }
}
