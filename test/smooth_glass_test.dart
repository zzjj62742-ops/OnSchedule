import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/widgets/focus_glass.dart';

void main() {
  test('sand levels move continuously including the old 25 keyframe boundaries',
      () {
    var last = SandLevels.at(0);
    double largest = 0;
    for (int i = 1; i <= 36000; i++) {
      final now = SandLevels.at(i / 36000);
      expect(now.upperY, greaterThanOrEqualTo(last.upperY - .000001));
      expect(now.lowerY, lessThanOrEqualTo(last.lowerY + .000001));
      expect(now.tip, lessThanOrEqualTo(last.tip + .000001));
      final dy = last.tip - now.tip;
      if (dy > largest) largest = dy;
      last = now;
    }
    expect(largest, lessThan(.1));
    expect(last.upperY, closeTo(253.85, .1));
    expect(last.lowerY, closeTo(344.73, .1));
  });
  testWidgets('idle, start, clock progress, pause, reset and second flip',
      (t) async {
    final key = GlobalKey();
    var elapsed = 0.0;
    Future<void> waitForImages() async {
      for (int i = 0; i < 7; i++) {
        await t.pump();
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
      }
      await t.pump();
    }

    var turns = 0;
    Future<void> show(bool started, bool running) async {
      await t.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
              child: RepaintBoundary(
                  key: key,
                  child: SizedBox.square(
                      dimension: 512,
                      child: FocusGlass(
                          started: started,
                          flowing: running,
                          turns: turns,
                          progress: elapsed,
                          sample: () => elapsed))))));
      await waitForImages();
    }

    Future<void> snap(String name) async {
      if (!const bool.fromEnvironment('CAPTURE')) return;
      await t.runAsync(() async {
        final a = await (key.currentContext!.findRenderObject()
                as RenderRepaintBoundary)
            .toImage();
        final data = await a.toByteData(format: ui.ImageByteFormat.png);
        File('../shot-$name.png').writeAsBytesSync(data!.buffer.asUint8List());
        a.dispose();
      });
    }

    await show(false, false);
    await snap('idle');
    expect(find.byType(Image), findsOneWidget);
    turns++;
    await show(true, false);
    await t.pump(const Duration(milliseconds: 390));
    for (var i = 0; i < 5; i++) {
      await waitForImages();
    }
    await snap('turn');
    expect(find.byType(Image), findsNothing);
    expect(find.byType(RawImage), findsOneWidget);
    await t.pump(const Duration(milliseconds: 390));
    await show(true, true);
    for (final i in [0, 1, 10, 30, 100, 250, 500, 750, 950, 990, 999, 1000]) {
      elapsed = i / 1000;
      await t.pump(const Duration(milliseconds: 50));
      await snap('$i');
      expect(t.takeException(), isNull);
    }
    elapsed = .5;
    await show(true, false);
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
    await snap('paused');
    await show(true, true);
    expect(t.binding.hasScheduledFrame, isTrue);
    elapsed = 0;
    await show(false, false);
    await snap('reset');
    expect(find.byType(Image), findsOneWidget);
    turns++;
    await show(true, false);
    await t.pump(const Duration(milliseconds: 120));
    await show(false, false);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
