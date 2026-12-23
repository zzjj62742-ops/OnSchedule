import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/widgets/drifting_cloud.dart';

void main() {
  testWidgets('sync cloud drifts without moving its button', (tester) async {
    Widget scene(bool reduce) => MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: const Center(child: DriftingCloud())));
    await tester.pumpWidget(scene(false));
    final icon = find.byIcon(Icons.cloud_rounded);
    final center = tester.getCenter(icon);
    await tester.pump(const Duration(milliseconds: 525));
    expect(tester.getCenter(icon).dx, greaterThan(center.dx));
    expect(tester.getCenter(icon).dy, lessThan(center.dy));
    expect(tester.getCenter(find.byType(DriftingCloud)), center);
    await tester.pumpWidget(scene(true));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getCenter(icon), center);
    await tester.pumpWidget(const SizedBox());
  });
}
