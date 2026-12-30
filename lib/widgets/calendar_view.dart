import 'priority_color.dart';
import 'package:onschedule/language.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/countdown_item.dart';
import '../models/holiday_engine.dart';
import '../models/planning.dart';
import '../models/task_item.dart';
import '../state/app_controller.dart';
import 'add_task_dialog.dart';
import 'task_detail_panel.dart';
import 'task_tile.dart';

class CalendarView extends StatefulWidget {
  final AppController controller;
  final bool isWide;
  final void Function(String taskId) onOpenTask;
  final VoidCallback? onOpenSettings;

  const CalendarView({
    super.key,
    required this.controller,
    required this.isWide,
    required this.onOpenTask,
    this.onOpenSettings,
  });

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  late DateTime _focusedMonth;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
    _selectedDay = DateTime(now.year, now.month, now.day);
    _weekly = widget.controller.syncedPrefs.calendarDefaultWeekly;
  }

  Future<void> _addTaskOnDate(DateTime date) async {
    final due = dateOnlyDue(DateTime(date.year, date.month, date.day));
    if (widget.isWide) {
      await showDialog<void>(
        context: context,
        builder: (_) => AddTaskDialog(
          controller: widget.controller,
          initialDueDate: due,
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => AddTaskDialog(
          controller: widget.controller,
          sheet: true,
          initialDueDate: due,
        ),
      );
    }
  }

  String _weekdayLabel(DateTime date) {
    final names = [
      tr('周一', 'Mon'),
      tr('周二', 'Tue'),
      tr('周三', 'Wed'),
      tr('周四', 'Thu'),
      tr('周五', 'Fri'),
      tr('周六', 'Sat'),
      tr('周日', 'Sun')
    ];
    return names[date.weekday - 1];
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<TaskItem>? _indexed;
  final _days = <DateTime, List<TaskItem>>{};
  List<TaskItem> _tasksForDay(DateTime day) {
    final tasks = widget.controller.allTasks;
    if (!identical(tasks, _indexed)) {
      _indexed = tasks;
      _days.clear();
      for (final task in tasks) {
        if (task.isTrashed || task.dueDate == null) continue;
        (_days[DateUtils.dateOnly(task.dueDate!.toLocal())] ??= []).add(task);
      }
    }
    return List<TaskItem>.of(_days[DateUtils.dateOnly(day)] ?? const [])
      ..sort((a, b) {
        if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
        return b.priority.value.compareTo(a.priority.value);
      });
  }

  bool _weekly = false;

  DateTime get _monday =>
      DateUtils.addDaysToDate(_selectedDay, 1 - _selectedDay.weekday);
  DateTime _cellDate(int day) => _weekly
      ? DateUtils.addDaysToDate(_monday, day - 1)
      : DateTime(_focusedMonth.year, _focusedMonth.month, day);

  void _move(int direction) {
    setState(() {
      if (_weekly) {
        _selectedDay = DateUtils.addDaysToDate(_selectedDay, direction * 7);
      } else {
        _selectedDay =
            DateTime(_focusedMonth.year, _focusedMonth.month + direction, 1);
      }
      _focusedMonth = DateTime(_selectedDay.year, _selectedDay.month);
    });
  }

  void _goToday() {
    final now = DateTime.now();
    setState(() {
      _focusedMonth = DateTime(now.year, now.month, 1);
      _selectedDay = DateTime(now.year, now.month, now.day);
    });
  }

  Future<void> _openTaskDetailModal(String taskId) async {
    if (!widget.isWide) {
      widget.onOpenTask(taskId);
      return;
    }
    final ctrl = widget.controller;
    ctrl.selectTask(taskId);
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: 560,
          height: 640,
          child: AnimatedBuilder(
            animation: ctrl,
            builder: (ctx, __) {
              TaskItem? latest;
              for (final t in ctrl.allTasks) {
                if (t.id == taskId) {
                  latest = t;
                  break;
                }
              }
              if (latest == null) {
                return Center(child: Text(tr('任务已删除', 'Task deleted')));
              }
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
                    child: Row(
                      children: [
                        Text(
                          tr('日程详情', 'Schedule'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TaskDetailPanel(
                      controller: ctrl,
                      task: latest,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _openDayPopup(DateTime date) async {
    final ctrl = widget.controller;
    final baseLabel = tr(
        '${DateFormat('yyyy年M月d日').format(date)} · ${_weekdayLabel(date)}',
        '${DateFormat('MMM d, yyyy').format(date)} · ${_weekdayLabel(date)}');
    final showDeco = ctrl.holidayPrefs.showCalendarDecorations;
    final lunarInfo = showDeco ? CountdownItem.solarToLunar(date) : null;
    final label =
        lunarInfo != null ? '$baseLabel · ${lunarInfo.label}' : baseLabel;
    final dayDeco = showDeco
        ? HolidayEngine.calendarDecoration(
            date,
            ctrl.holidayPrefs,
            ctrl.personalCountdowns,
          )
        : null;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 560,
            height: 520,
            child: AnimatedBuilder(
              animation: ctrl,
              builder: (_, __) {
                final dayTasks = _tasksForDay(date);
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 10, 10),
                      child: Row(
                        children: [
                          Icon(Icons.event_outlined,
                              size: 20, color: cs.primary),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: cs.primary.withAlpha(20),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              tr('${dayTasks.length} 项日程',
                                  'Events: ${dayTasks.length}'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: cs.primary,
                              ),
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: tr('新建任务', 'New task'),
                            icon: const Icon(Icons.add_rounded),
                            onPressed: () => _addTaskOnDate(date),
                          ),
                          IconButton(
                            tooltip: tr('关闭', 'Close'),
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: cs.outlineVariant.withAlpha(100),
                    ),
                    if (dayDeco != null &&
                        dayDeco.dayCountdowns.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final cd in dayDeco.dayCountdowns)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                avatar: Text(cd.emoji),
                                label: Text(cd.title),
                              ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: dayTasks.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.event_available_outlined,
                                    size: 46,
                                    color: cs.outline.withAlpha(120),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    tr('当天暂无日程', 'No events'),
                                    style: TextStyle(
                                      color: cs.onSurface.withAlpha(130),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              itemCount: dayTasks.length,
                              itemBuilder: (_, i) {
                                final t = dayTasks[i];
                                final subs = ctrl.subtasksForTask(t.id);
                                final atts = ctrl.attachmentsForTask(t.id);
                                return TaskTile(
                                  task: t,
                                  list: ctrl.getListById(t.listId),
                                  subtaskCount: subs.length,
                                  completedSubtaskCount:
                                      subs.where((s) => s.isCompleted).length,
                                  attachmentCount: atts.length,
                                  isSelected: false,
                                  showCompleteButton: false,
                                  onToggle: () => ctrl.toggleTaskCompleted(t),
                                  onTap: () {
                                    Navigator.of(ctx).pop();
                                    _openTaskDetailModal(t.id);
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Color _chipColor(TaskItem task, ColorScheme cs) {
    if (task.priority != TaskPriority.none) return task.priority.color;
    final list = widget.controller.getListById(task.listId);
    return list?.color ?? cs.primary;
  }

  Widget _buildWideFullCalendar(
    BuildContext context,
    DateTime today,
    int leadingEmpty,
    int daysInMonth,
    int numWeeks,
  ) {
    final cs = Theme.of(context).colorScheme;
    final borderColor = cs.outlineVariant.withAlpha(110);

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: List.generate(numWeeks, (weekIdx) {
              return Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: List.generate(7, (colIdx) {
                    final cellIndex = weekIdx * 7 + colIdx;
                    final dayNum = cellIndex - leadingEmpty + 1;
                    final inMonth = dayNum >= 1 && dayNum <= daysInMonth;
                    final date = inMonth ? _cellDate(dayNum) : null;
                    final isToday = date != null && _isSameDay(date, today);
                    final isSelected =
                        date != null && _isSameDay(date, _selectedDay);
                    final dayTasks =
                        date != null ? _tasksForDay(date) : const <TaskItem>[];
                    final holidayPrefs = widget.controller.holidayPrefs;
                    final deco =
                        (date != null && holidayPrefs.showCalendarDecorations)
                            ? HolidayEngine.calendarDecoration(
                                date,
                                holidayPrefs,
                                widget.controller.personalCountdowns,
                              )
                            : null;

                    return Expanded(
                      child: InkWell(
                        onTap: date == null
                            ? null
                            : () {
                                setState(() => _selectedDay = date);
                                _openDayPopup(date);
                              },
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: !inMonth
                                ? cs.surfaceContainerLowest.withAlpha(110)
                                : (isSelected
                                    ? cs.primary.withAlpha(16)
                                    : null),
                            border: isSelected
                                ? Border.all(
                                    color: cs.primary.withAlpha(140),
                                    width: 1.4,
                                  )
                                : Border(
                                    right: colIdx < 6
                                        ? BorderSide(
                                            color: borderColor,
                                            width: 0.8,
                                          )
                                        : BorderSide.none,
                                    bottom: weekIdx < numWeeks - 1
                                        ? BorderSide(
                                            color: borderColor,
                                            width: 0.8,
                                          )
                                        : BorderSide.none,
                                  ),
                          ),
                          child: date == null
                              ? const SizedBox.shrink()
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 24,
                                          height: 24,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: isToday
                                                ? cs.primary
                                                : Colors.transparent,
                                          ),
                                          child: Text(
                                            '${date.day}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: isToday
                                                  ? FontWeight.bold
                                                  : FontWeight.w500,
                                              color: isToday
                                                  ? Colors.white
                                                  : cs.onSurface,
                                            ),
                                          ),
                                        ),
                                        if (deco != null &&
                                            deco.subLabel.isNotEmpty) ...[
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              deco.subLabel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: deco.isHighlight
                                                    ? FontWeight.w600
                                                    : FontWeight.w400,
                                                color: deco.isHighlight
                                                    ? cs.primary
                                                    : cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Expanded(
                                      child: ListView(
                                        physics: const ClampingScrollPhysics(),
                                        children: [
                                          ...dayTasks.take(4).map((t) {
                                            final c = _chipColor(t, cs);
                                            return Container(
                                              margin: const EdgeInsets.only(
                                                bottom: 3,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: t.isCompleted
                                                    ? cs.surfaceContainerHighest
                                                    : c.withAlpha(26),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border(
                                                  left: BorderSide(
                                                    color: t.isCompleted
                                                        ? cs.outline
                                                        : c,
                                                    width: 3,
                                                  ),
                                                ),
                                              ),
                                              child: Text(
                                                t.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  decoration: t.isCompleted
                                                      ? TextDecoration
                                                          .lineThrough
                                                      : null,
                                                  color: t.isCompleted
                                                      ? cs.onSurface
                                                          .withAlpha(110)
                                                      : cs.onSurface,
                                                ),
                                              ),
                                            );
                                          }),
                                          if (dayTasks.length > 4)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                left: 4,
                                              ),
                                              child: Text(
                                                tr('+${dayTasks.length - 4} 更多',
                                                    '+${dayTasks.length - 4} more'),
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: cs.primary,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final firstOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final leadingEmpty = _weekly ? 0 : firstOfMonth.weekday - 1;
    final daysInMonth = _weekly
        ? 7
        : DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final numWeeks = (leadingEmpty + daysInMonth + 6) ~/ 7;
    final totalCells = numWeeks * 7;

    final selectedTasks = _tasksForDay(_selectedDay);
    final selectedLabel =
        DateFormat(tr('yyyy年M月d日', 'MMM d, yyyy')).format(_selectedDay);
    final borderColor = cs.outlineVariant.withAlpha(150);

    return Column(
      children: [
        Center(
            child: SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: false, label: Text(tr('月历视图', 'Month'))),
            ButtonSegment(value: true, label: Text(tr('周历视图', 'Week'))),
          ],
          selected: {_weekly},
          onSelectionChanged: (values) =>
              setState(() => _weekly = values.single),
        )),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
          child: Row(
            children: [
              IconButton(
                tooltip: _weekly
                    ? tr('上一周', 'Previous week')
                    : tr('上个月', 'Previous month'),
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _move(-1),
              ),
              Flexible(
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _weekly
                            ? '${DateFormat("yyyy/M/d").format(_monday)} – ${DateFormat("M/d").format(_cellDate(7))}'
                            : DateFormat(tr('yyyy年 M月', 'MMMM yyyy'))
                                .format(_focusedMonth),
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                      ))),
              IconButton(
                tooltip:
                    _weekly ? tr('下一周', 'Next week') : tr('下个月', 'Next month'),
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _move(1),
              ),
              const SizedBox(width: 8),
              FilterChip(
                visualDensity: VisualDensity.compact,
                showCheckmark: false,
                label: Text(
                  tr('农历/倒数', 'Lunar'),
                  style: const TextStyle(fontSize: 12),
                ),
                selected:
                    widget.controller.holidayPrefs.showCalendarDecorations,
                onSelected: (v) {
                  widget.controller.updateHolidayPrefs(
                    widget.controller.holidayPrefs
                        .copyWith(showCalendarDecorations: v),
                  );
                },
              ),
              const SizedBox(width: 6),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: _goToday,
                child: Text(tr('今天', 'Today'), style: TextStyle(fontSize: 12)),
              ),
              if (widget.onOpenSettings != null) ...[
                const SizedBox(width: 2),
                IconButton(
                  tooltip: tr('日历设置', 'Calendar settings'),
                  icon: const Icon(Icons.settings_outlined, size: 20),
                  onPressed: widget.onOpenSettings,
                ),
              ],
            ],
          ),
        ),
        if (_weekly)
          Expanded(child: Builder(builder: (_) {
            Widget column(int i) {
              final day = _cellDate(i + 1);
              final tasks = _tasksForDay(day)
                ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
              final current = _isSameDay(day, today);
              return Card(
                  margin: const EdgeInsets.fromLTRB(3, 2, 3, 7),
                  elevation: 0,
                  clipBehavior: Clip.antiAlias,
                  color: current
                      ? Color.alphaBlend(cs.primary.withAlpha(9), cs.surface)
                      : cs.surface,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                      side: BorderSide(
                          color: current
                              ? cs.primary.withAlpha(140)
                              : cs.outlineVariant.withAlpha(150))),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Material(
                        color: current ? cs.primary : cs.surfaceContainerLow,
                        child: InkWell(
                            onTap: () => _openDayPopup(day),
                            child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 11),
                                child: Row(children: [
                                  Expanded(
                                      child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                              [
                                                _weekdayLabel(day),
                                                DateFormat('M/d').format(day)
                                              ].join('  '),
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: current
                                                      ? cs.onPrimary
                                                      : cs.onSurface)))),
                                  const SizedBox(width: 3),
                                  Text(tasks.length.toString(),
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: current
                                              ? cs.onPrimary
                                              : cs.onSurfaceVariant)),
                                ])))),
                    for (final task in tasks)
                      InkWell(
                          onTap: () => _openTaskDetailModal(task.id),
                          child: Container(
                              width: double.infinity,
                              margin: const EdgeInsets.fromLTRB(8, 9, 8, 9),
                              padding: const EdgeInsets.only(left: 7),
                              decoration: BoxDecoration(
                                  border: Border(
                                      left: BorderSide(
                                          width: 3,
                                          color: task.isCompleted
                                              ? cs.outlineVariant
                                              : widget.controller
                                                      .getListById(task.listId)
                                                      ?.color ??
                                                  cs.primary))),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        DateFormat('HH:mm')
                                            .format(task.dueDate!.toLocal()),
                                        style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 11,
                                            color: task.isOverdue
                                                ? cs.error
                                                : cs.onSurfaceVariant)),
                                    const SizedBox(height: 3),
                                    Text(task.title,
                                        style: TextStyle(
                                            fontSize: 13,
                                            height: 1.35,
                                            color: task.isCompleted
                                                ? cs.outline
                                                : cs.onSurface,
                                            decoration: task.isCompleted
                                                ? TextDecoration.lineThrough
                                                : null)),
                                  ]))),
                  ]));
            }

            return ListView(key: ValueKey(_monday), children: [
              if (widget.isWide)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (int i = 0; i < 7; i++) Expanded(child: column(i))
                ])
              else
                for (int i = 0; i < 7; i++) column(i),
            ]);
          }))
        else ...[
          // Weekday labels
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                tr('周一', 'Mon'),
                tr('周二', 'Tue'),
                tr('周三', 'Wed'),
                tr('周四', 'Thu'),
                tr('周五', 'Fri'),
                tr('周六', 'Sat'),
                tr('周日', 'Sun')
              ]
                  .map(
                    (w) => Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            w,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),

          // Wide desktop: full-screen bordered calendar grid with task titles inside cells
          if (widget.isWide)
            _buildWideFullCalendar(
              context,
              today,
              leadingEmpty,
              daysInMonth,
              numWeeks,
            )
          else ...[
            // Mobile: bordered compact grid + selected day task list below
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: borderColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                clipBehavior: Clip.antiAlias,
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    childAspectRatio: 0.78,
                  ),
                  itemCount: totalCells,
                  itemBuilder: (_, index) {
                    final dayNum = index - leadingEmpty + 1;
                    if (dayNum < 1 || dayNum > daysInMonth) {
                      return Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: borderColor, width: 0.4),
                          color: cs.surfaceContainerLowest.withAlpha(120),
                        ),
                      );
                    }
                    final date = _cellDate(dayNum);
                    final isSelected = _isSameDay(date, _selectedDay);
                    final isToday = _isSameDay(date, today);
                    final dayTasks = _tasksForDay(date);
                    final holidayPrefs = widget.controller.holidayPrefs;
                    final deco = holidayPrefs.showCalendarDecorations
                        ? HolidayEngine.calendarDecoration(
                            date,
                            holidayPrefs,
                            widget.controller.personalCountdowns,
                          )
                        : null;

                    return GestureDetector(
                      onTap: () => setState(() => _selectedDay = date),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          border: Border.all(color: borderColor, width: 0.4),
                          color: isSelected
                              ? cs.primary.withAlpha(30)
                              : (isToday
                                  ? cs.primary.withAlpha(15)
                                  : Theme.of(context).cardColor),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color:
                                    isToday ? cs.primary : Colors.transparent,
                              ),
                              child: Text(
                                '${date.day}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isToday || isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: isToday ? Colors.white : cs.onSurface,
                                ),
                              ),
                            ),
                            if (deco != null && deco.subLabel.isNotEmpty)
                              Text(
                                deco.subLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 8.5,
                                  height: 1.15,
                                  fontWeight: deco.isHighlight
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: deco.isHighlight
                                      ? cs.primary
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                            const SizedBox(height: 1.5),
                            ...dayTasks.take(2).map(
                                  (t) => Container(
                                    width: double.infinity,
                                    margin: const EdgeInsets.only(bottom: 1.5),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                      vertical: 0.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _chipColor(t, cs).withAlpha(32),
                                      borderRadius: BorderRadius.circular(3),
                                      border: Border(
                                        left: BorderSide(
                                          color: _chipColor(t, cs),
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      t.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 8),
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const Divider(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
              child: Row(
                children: [
                  Flexible(
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.controller.holidayPrefs
                                    .showCalendarDecorations
                                ? '$selectedLabel · ${_weekdayLabel(_selectedDay)} · ${CountdownItem.solarToLunar(_selectedDay).label}'
                                : '$selectedLabel · ${_weekdayLabel(_selectedDay)}',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ))),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: cs.primary.withAlpha(20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      tr('${selectedTasks.length} 项日程',
                          'Events: ${selectedTasks.length}'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: cs.primary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: tr('新建任务', 'New task'),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.add_rounded, size: 20, color: cs.primary),
                    onPressed: () => _addTaskOnDate(_selectedDay),
                  ),
                ],
              ),
            ),
            Expanded(
              child: selectedTasks.isEmpty
                  ? Center(
                      child: Text(
                        tr('$selectedLabel 暂无日程',
                            'No events on $selectedLabel'),
                        style: TextStyle(color: cs.onSurface.withAlpha(130)),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 70),
                      itemCount: selectedTasks.length,
                      itemBuilder: (_, idx) {
                        final task = selectedTasks[idx];
                        final subtasks =
                            widget.controller.subtasksForTask(task.id);
                        final attachments =
                            widget.controller.attachmentsForTask(task.id);
                        return TaskTile(
                          task: task,
                          list: widget.controller.getListById(task.listId),
                          subtaskCount: subtasks.length,
                          completedSubtaskCount:
                              subtasks.where((s) => s.isCompleted).length,
                          attachmentCount: attachments.length,
                          isSelected: false,
                          showCompleteButton: false,
                          onToggle: () =>
                              widget.controller.toggleTaskCompleted(task),
                          onTap: () => widget.onOpenTask(task.id),
                        );
                      },
                    ),
            ),
          ],
        ],
      ],
    );
  }
}
