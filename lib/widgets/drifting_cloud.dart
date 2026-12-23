import 'dart:math' as math;
import 'package:flutter/material.dart';

class DriftingCloud extends StatefulWidget {
  const DriftingCloud({super.key});

  @override
  State<DriftingCloud> createState() => _DriftingCloudState();
}

class _DriftingCloudState extends State<DriftingCloud>
    with SingleTickerProviderStateMixin {
  late final _drift = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 4200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _drift.reset();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _drift,
      child:
          const Icon(Icons.cloud_rounded, color: Color(0xff4772fa), size: 23),
      builder: (_, child) {
        final a = _drift.value * 2 * math.pi;
        return Transform.translate(
            offset: Offset(3.4 * math.sin(a), -1.7 * math.sin(2 * a)),
            child: child);
      });
}
