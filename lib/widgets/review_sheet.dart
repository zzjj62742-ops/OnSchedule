import 'package:flutter/material.dart';

import '../language.dart';
import '../models/habit_item.dart';
import '../models/review_models.dart';
import '../state/app_controller.dart';

Future<void> openEveningCheckInSheet(
  BuildContext context,
  AppController controller,
) async {
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => _EveningCheckInSheet(controller: controller),
  );
}

class _EveningCheckInSheet extends StatelessWidget {
  final AppController controller;

  const _EveningCheckInSheet({required this.controller});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrow = todayStart.add(const Duration(days: 1));
    final tomorrowKey =
        '${tomorrow.year.toString().padLeft(4, '0')}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';

    return ListenableBuilder(
      listenable: controller,
      builder: (ctx, _) {
        final todayMood = controller.moodForDate(now);
        final completedToday = controller.allTasks.where((t) {
          if (!t.isCompleted || t.completedAt == null || t.isTrashed) {
            return false;
          }
          final c = t.completedAt!.toLocal();
          return c.year == now.year && c.month == now.month && c.day == now.day;
        }).length;
        final focusMinutes = controller.todayFocusMinutes;
        final habitsDone = controller.activeHabits
            .where((h) => h.isCheckedOn(now))
            .length;
        final tomorrowAlarms = controller.builtInAlarms
            .where((a) => a.date == tomorrowKey)
            .toList()
          ..sort((a, b) => a.triggerAtMs.compareTo(b.triggerAtMs));

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      tr('睡前极简收尾', 'Evening check-in'),
                      style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  tr('点一下今天的心情（无需打字）', 'Tap your mood for today'),
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final opt in kMoodOptions)
                      ChoiceChip(
                        showCheckmark: false,
                        selected: todayMood == opt.emoji,
                        label: Text(
                          '${opt.emoji} ${tr(opt.labelZh, opt.labelEn)}',
                          style: const TextStyle(fontSize: 14),
                        ),
                        onSelected: (_) =>
                            controller.recordMoodCheckIn(now, opt.emoji),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _StatPill(
                      label: tr('今日完成', 'Done'),
                      value: '$completedToday',
                      color: cs.primary,
                    ),
                    const SizedBox(width: 8),
                    _StatPill(
                      label: tr('专注分钟', 'Focus min'),
                      value: '$focusMinutes',
                      color: cs.tertiary,
                    ),
                    const SizedBox(width: 8),
                    _StatPill(
                      label: tr('习惯打卡', 'Habits'),
                      value: '$habitsDone',
                      color: Colors.teal,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  tr('明日已托管闹钟（只读）', 'Tomorrow alarms'),
                  style: Theme.of(ctx).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                if (tomorrowAlarms.isEmpty)
                  Text(
                    tr('明天暂无内置闹钟', 'No alarms scheduled for tomorrow'),
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5),
                  )
                else
                  for (final a in tomorrowAlarms.take(6))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Icon(Icons.alarm_on_rounded,
                              size: 16, color: cs.primary),
                          const SizedBox(width: 8),
                          Text(
                            a.formattedTime,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              a.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> openPeriodicReviewPage(
  BuildContext context,
  AppController controller,
) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PeriodicReviewPage(controller: controller),
    ),
  );
}

class PeriodicReviewPage extends StatefulWidget {
  final AppController controller;

  const PeriodicReviewPage({super.key, required this.controller});

  @override
  State<PeriodicReviewPage> createState() => _PeriodicReviewPageState();
}

class _PeriodicReviewPageState extends State<PeriodicReviewPage> {
  int _tab = 0; // 0 = week, 1 = month, 2 = year
  int _offset = 0;

  ({DateTime start, DateTime end, String label}) _rangeFor(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (_tab == 0) {
      final mon = today
          .subtract(Duration(days: today.weekday - 1))
          .add(Duration(days: _offset * 7));
      final sun = mon.add(const Duration(days: 6));
      return (
        start: mon,
        end: DateTime(sun.year, sun.month, sun.day, 23, 59, 59),
        label: '${mon.month}/${mon.day} – ${sun.month}/${sun.day}',
      );
    }
    if (_tab == 1) {
      final mStart = DateTime(now.year, now.month + _offset, 1);
      final mEnd = DateTime(mStart.year, mStart.month + 1, 0, 23, 59, 59);
      return (
        start: mStart,
        end: mEnd,
        label: tr('${mStart.year}年${mStart.month}月',
            '${mStart.year}-${mStart.month}'),
      );
    }
    final y = now.year + _offset;
    return (
      start: DateTime(y, 1, 1),
      end: DateTime(y, 12, 31, 23, 59, 59),
      label: tr('$y年', '$y'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (ctx, _) {
        final range = _rangeFor(DateTime.now());
        final completed = ctrl.allTasks.where((t) {
          if (!t.isCompleted || t.completedAt == null || t.isTrashed) {
            return false;
          }
          final c = t.completedAt!.toLocal();
          return !c.isBefore(range.start) && !c.isAfter(range.end);
        }).length;

        final focusMinutes = (ctrl.focusSessions
                .where((s) {
                  final d = s.startedAt.toLocal();
                  return !d.isBefore(range.start) && !d.isAfter(range.end);
                })
                .fold<int>(0, (sum, s) => sum + s.durationSeconds) /
            60)
            .round();

        var habitChecks = 0;
        final startKey = HabitItem.dateKey(range.start);
        final endKey = HabitItem.dateKey(range.end);
        for (final h in ctrl.activeHabits) {
          for (final k in h.checkIns) {
            if (k.compareTo(startKey) >= 0 && k.compareTo(endKey) <= 0) {
              habitChecks++;
            }
          }
        }

        final moodCounts = <String, int>{};
        for (final m in ctrl.moodCheckIns) {
          if (m.date.compareTo(startKey) >= 0 &&
              m.date.compareTo(endKey) <= 0) {
            moodCounts[m.emoji] = (moodCounts[m.emoji] ?? 0) + 1;
          }
        }

        return Scaffold(
          backgroundColor: cs.surfaceContainerLow,
          appBar: AppBar(
            backgroundColor: cs.surfaceContainerLow,
            title: Text(tr('数据复盘', 'Review')),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 0, label: Text(tr('周报', 'Week'))),
                      ButtonSegment(value: 1, label: Text(tr('月报', 'Month'))),
                      ButtonSegment(value: 2, label: Text(tr('年报', 'Year'))),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (sel) => setState(() {
                      _tab = sel.first;
                      _offset = 0;
                    }),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => setState(() => _offset--),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            range.label,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: _offset >= 0
                            ? null
                            : () => setState(() => _offset++),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _StatPill(
                        label: tr('完成任务', 'Tasks'),
                        value: '$completed',
                        color: cs.primary,
                      ),
                      const SizedBox(width: 10),
                      _StatPill(
                        label: tr('专注分钟', 'Focus min'),
                        value: '$focusMinutes',
                        color: cs.tertiary,
                      ),
                      const SizedBox(width: 10),
                      _StatPill(
                        label: tr('习惯打卡', 'Habits'),
                        value: '$habitChecks',
                        color: Colors.teal,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('心情分布', 'Mood distribution'),
                          style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 10),
                        if (moodCounts.isEmpty)
                          Text(
                            tr('该周期内暂无心情记录', 'No mood check-ins yet'),
                            style: TextStyle(color: cs.onSurfaceVariant),
                          )
                        else
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              for (final entry in moodCounts.entries)
                                Chip(
                                  label: Text(
                                    '${entry.key} × ${entry.value}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
