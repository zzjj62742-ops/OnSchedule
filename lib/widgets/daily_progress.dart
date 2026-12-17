import 'package:flutter/material.dart';
import '../models/planning.dart';

class DailyProgress extends StatelessWidget {
  final DayReview day;
  const DailyProgress(this.day, {super.key});
  @override
  Widget build(BuildContext context) {
    final count = '${day.done.length} / ${day.total}';
    return InkWell(
      onTap: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text('今日复盘   $count'),
                content: SizedBox(
                    width: 380,
                    child: ListView(shrinkWrap: true, children: [
                      for (final group in [
                        ('待完成 · 含逾期', day.pending),
                        ('今天已完成', day.done)
                      ]) ...[
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Text('${group.$1}  ${group.$2.length}',
                                style: Theme.of(context).textTheme.titleSmall)),
                        for (final t in group.$2)
                          ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                  t.isCompleted
                                      ? Icons.check_circle_outline
                                      : Icons.schedule,
                                  color: Theme.of(context).colorScheme.primary),
                              title: Text(t.title),
                              subtitle: t.isOverdue && !t.isCompleted
                                  ? const Text('已逾期')
                                  : null),
                      ],
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭'))
                ],
              )),
      child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(children: [
            Text('今日  $count', style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(width: 12),
            Expanded(
                child: TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    tween: Tween(
                        begin: 0,
                        end: day.total == 0 ? 0 : day.done.length / day.total),
                    builder: (_, v, __) => LinearProgressIndicator(
                        value: v,
                        minHeight: 5,
                        borderRadius: BorderRadius.circular(5)))),
            const SizedBox(width: 12),
            const Text('复盘'),
            const Icon(Icons.chevron_right, size: 16),
          ])),
    );
  }
}

class TaskMotion extends StatelessWidget {
  final bool entering, leaving;
  final Widget child;
  const TaskMotion(
      {super.key,
      required this.entering,
      required this.leaving,
      required this.child});
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    Widget row = child;
    if (entering && !reduced) {
      row = TweenAnimationBuilder<double>(
          duration: const Duration(milliseconds: 700),
          tween: Tween(begin: 0, end: 1),
          child: child,
          builder: (context, t, child) => Transform.translate(
              offset: Offset(
                  0, 10 * (1 - Curves.easeOut.transform((t * 2).clamp(0, 1)))),
              child: ColoredBox(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withAlpha((35 * (1 - t)).round()),
                  child: child)));
    }
    return TweenAnimationBuilder<double>(
        duration: Duration(milliseconds: reduced ? 0 : 780),
        tween: Tween(begin: 0, end: leaving ? 1 : 0),
        child: row,
        builder: (context, t, child) {
          final factor =
              1 - const Interval(.70, 1, curve: Curves.easeInOut).transform(t);
          return ClipRect(
              child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: factor,
                  child: Opacity(opacity: factor, child: child)));
        });
  }
}
