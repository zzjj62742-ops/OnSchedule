import 'package:flutter/material.dart';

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
