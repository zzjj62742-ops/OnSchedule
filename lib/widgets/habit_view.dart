import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../language.dart';
import '../models/countdown_item.dart';
import '../models/habit_item.dart';
import '../state/app_controller.dart';

class HabitView extends StatelessWidget {
  final AppController controller;
  final VoidCallback? onOpenSettings;

  const HabitView({
    super.key,
    required this.controller,
    this.onOpenSettings,
  });

  static const _uuid = Uuid();

  Future<void> _openEditor(BuildContext context, [HabitItem? existing]) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    var emoji = existing?.emoji ?? '✨';
    var hue = existing?.colorHue;

    final saved = await showDialog<HabitItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final cs = Theme.of(ctx).colorScheme;
          return AlertDialog(
            title: Text(
              existing == null
                  ? tr('新建习惯', 'New habit')
                  : tr('编辑习惯', 'Edit habit'),
            ),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: titleCtrl,
                      autofocus: existing == null,
                      decoration: InputDecoration(
                        labelText: tr('习惯名称', 'Habit name'),
                        hintText: tr('例如：喝水 8 杯 / 运动 30 分钟', 'e.g. Drink water'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(tr('图标', 'Icon'),
                        style: Theme.of(ctx).textTheme.labelLarge),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final em in HabitItem.emojiPresets)
                          ChoiceChip(
                            label: Text(em, style: const TextStyle(fontSize: 16)),
                            selected: emoji == em,
                            showCheckmark: false,
                            onSelected: (_) => setState(() => emoji = em),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(tr('颜色', 'Color'),
                        style: Theme.of(ctx).textTheme.labelLarge),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        GestureDetector(
                          onTap: () => setState(() => hue = null),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: cs.primary,
                              shape: BoxShape.circle,
                              border: hue == null
                                  ? Border.all(color: cs.onSurface, width: 2.2)
                                  : null,
                            ),
                            child: hue == null
                                ? const Icon(Icons.check,
                                    size: 14, color: Colors.white)
                                : null,
                          ),
                        ),
                        for (final h in CountdownItem.huePresets)
                          GestureDetector(
                            onTap: () => setState(() => hue = h),
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: CountdownItem.accentFromHue(
                                  h,
                                  cs.brightness,
                                  cs.primary,
                                ),
                                shape: BoxShape.circle,
                                border: hue == h
                                    ? Border.all(color: cs.onSurface, width: 2.2)
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(tr('取消', 'Cancel')),
              ),
              FilledButton(
                onPressed: () {
                  final title = titleCtrl.text.trim();
                  if (title.isEmpty) return;
                  final now = DateTime.now().toUtc();
                  Navigator.of(ctx).pop(
                    existing != null
                        ? existing.copyWith(
                            title: title,
                            emoji: emoji,
                            colorHue: hue,
                            clearColorHue: hue == null,
                            updatedAt: now,
                          )
                        : HabitItem(
                            id: _uuid.v4(),
                            title: title,
                            emoji: emoji,
                            colorHue: hue,
                            createdAt: now,
                            updatedAt: now,
                          ),
                  );
                },
                child: Text(tr('保存', 'Save')),
              ),
            ],
          );
        },
      ),
    );
    titleCtrl.dispose();
    if (saved != null) {
      await controller.saveHabit(saved);
    }
  }

  Future<void> _openCalendar(BuildContext context, HabitItem item) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _HabitCalendarDialog(
        controller: controller,
        habitId: item.id,
        onEdit: (current) => _openEditor(context, current),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    const weekLabels = ['一', '二', '三', '四', '五', '六', '日'];

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final habits = controller.activeHabits;
        return Scaffold(
          backgroundColor: cs.surfaceContainerLow,
          appBar: AppBar(
            backgroundColor: cs.surfaceContainerLow,
            title: Text(tr('习惯打卡', 'Habits')),
            actions: [
              IconButton(
                tooltip: tr('新建习惯', 'New habit'),
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _openEditor(context),
              ),
              if (onOpenSettings != null)
                IconButton(
                  tooltip: tr('习惯设置', 'Habit settings'),
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: onOpenSettings,
                ),
            ],
          ),
          body: habits.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.track_changes_rounded,
                            size: 48, color: cs.outline),
                        const SizedBox(height: 12),
                        Text(
                          tr(
                            '还没有习惯，点右上角 + 添加一个吧',
                            'No habits yet. Tap + to add one.',
                          ),
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                      itemCount: habits.length,
                      itemBuilder: (context, i) {
                        final h = habits[i];
                        final accent = h.colorHue != null
                            ? CountdownItem.accentFromHue(
                                h.colorHue!,
                                cs.brightness,
                                cs.primary,
                              )
                            : cs.primary;
                        final checkedToday = h.isCheckedOn(today);
                        final streak = h.currentStreak(now);
                        final weekChecks = h.currentWeekChecks(now);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Material(
                            color: cs.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(18),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => _openCalendar(context, h),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.14),
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        h.emoji,
                                        style: const TextStyle(fontSize: 21),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  h.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                streak > 0
                                                    ? tr('🔥 连续 $streak 天',
                                                        '🔥 ${streak}d')
                                                    : tr('今日待打卡', 'Not yet'),
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: streak > 0
                                                      ? accent
                                                      : cs.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              for (var d = 0; d < 7; d++) ...[
                                                if (d > 0)
                                                  const SizedBox(width: 6),
                                                Builder(builder: (_) {
                                                  final dayDate = monday.add(
                                                    Duration(days: d),
                                                  );
                                                  final isFuture =
                                                      dayDate.isAfter(today);
                                                  final done = weekChecks[d];
                                                  return GestureDetector(
                                                    onTap: isFuture
                                                        ? null
                                                        : () => controller
                                                            .toggleHabitDate(
                                                              h.id,
                                                              dayDate,
                                                            ),
                                                    child: Column(
                                                      children: [
                                                        Text(
                                                          weekLabels[d],
                                                          style: TextStyle(
                                                            fontSize: 9.5,
                                                            color: cs
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                        const SizedBox(height: 2),
                                                        Container(
                                                          width: 14,
                                                          height: 14,
                                                          decoration:
                                                              BoxDecoration(
                                                            shape:
                                                                BoxShape.circle,
                                                            color: done
                                                                ? accent
                                                                : (isFuture
                                                                    ? cs.outlineVariant
                                                                        .withAlpha(60)
                                                                    : cs.surfaceContainerHigh),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                }),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton.filledTonal(
                                      tooltip: checkedToday
                                          ? tr('取消今日打卡', 'Uncheck today')
                                          : tr('今日打卡', 'Check in today'),
                                      style: IconButton.styleFrom(
                                        backgroundColor: checkedToday
                                            ? accent
                                            : accent.withValues(alpha: 0.14),
                                        foregroundColor: checkedToday
                                            ? Colors.white
                                            : accent,
                                      ),
                                      icon: Icon(
                                        checkedToday
                                            ? Icons.check_rounded
                                            : Icons.circle_outlined,
                                      ),
                                      onPressed: () => controller
                                          .toggleHabitDate(h.id, today),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _HabitCalendarDialog extends StatefulWidget {
  final AppController controller;
  final String habitId;
  final Future<void> Function(HabitItem item) onEdit;

  const _HabitCalendarDialog({
    required this.controller,
    required this.habitId,
    required this.onEdit,
  });

  @override
  State<_HabitCalendarDialog> createState() => _HabitCalendarDialogState();
}

class _HabitCalendarDialogState extends State<_HabitCalendarDialog> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    const weekHeaders = ['一', '二', '三', '四', '五', '六', '日'];

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (ctx, _) {
        final habit = widget.controller.activeHabits
            .where((h) => h.id == widget.habitId)
            .firstOrNull;
        if (habit == null) {
          return AlertDialog(
            content: Text(tr('该习惯已删除', 'Habit deleted')),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(tr('关闭', 'Close')),
              ),
            ],
          );
        }
        final accent = habit.colorHue != null
            ? CountdownItem.accentFromHue(
                habit.colorHue!,
                cs.brightness,
                cs.primary,
              )
            : cs.primary;
        final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
        final leadingBlanks = _month.weekday - 1;
        final monthCount = habit.monthCheckCount(_month.year, _month.month);

        return AlertDialog(
          title: Row(
            children: [
              Text(habit.emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  habit.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: tr('编辑', 'Edit'),
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: () => widget.onEdit(habit),
              ),
              IconButton(
                tooltip: tr('删除', 'Delete'),
                icon: Icon(Icons.delete_outline, size: 20, color: cs.error),
                onPressed: () async {
                  await widget.controller.deleteHabit(habit.id);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => setState(() {
                        _month = DateTime(_month.year, _month.month - 1, 1);
                      }),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          tr('${_month.year}年${_month.month}月',
                              '${_month.year}-${_month.month}'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setState(() {
                        _month = DateTime(_month.year, _month.month + 1, 1);
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final w in weekHeaders)
                      Expanded(
                        child: Center(
                          child: Text(
                            w,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemCount: leadingBlanks + daysInMonth,
                  itemBuilder: (_, idx) {
                    if (idx < leadingBlanks) return const SizedBox.shrink();
                    final day = idx - leadingBlanks + 1;
                    final d = DateTime(_month.year, _month.month, day);
                    final isFuture = d.isAfter(today);
                    final done = habit.isCheckedOn(d);
                    return InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: isFuture
                          ? null
                          : () =>
                              widget.controller.toggleHabitDate(habit.id, d),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: done
                              ? accent
                              : (isFuture
                                  ? Colors.transparent
                                  : cs.surfaceContainerHigh),
                        ),
                        child: Text(
                          done ? '✓' : '$day',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                done ? FontWeight.w700 : FontWeight.w500,
                            color: done
                                ? Colors.white
                                : (isFuture
                                    ? cs.outline.withAlpha(110)
                                    : cs.onSurface),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  tr(
                    '本月已坚持 $monthCount 天 · 最长连续 ${habit.bestStreak} 天',
                    '$monthCount days this month · Best ${habit.bestStreak}d',
                  ),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(tr('完成', 'Done')),
            ),
          ],
        );
      },
    );
  }
}
