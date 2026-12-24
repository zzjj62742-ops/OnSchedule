import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:onschedule/state/app_controller.dart';
import 'package:onschedule/widgets/focus_timer.dart';
import 'package:onschedule/widgets/focus_glass.dart';

void main() {
  test('duration persists and invalid values have no effect', () async {
    SharedPreferences.setMockInitialValues({});
    final first = FocusClock();
    addTearDown(first.dispose);
    await first.configure(const Duration(minutes: 32, seconds: 15));
    await first.configure(Duration.zero);
    await first.configure(const Duration(minutes: 181));
    final next = FocusClock();
    addTearDown(next.dispose);
    await next.loadDurations();
    expect(next.label, '32:15');
    next.toggle();
    next.tick(next.deadline!);
    expect(next.label, '32:15');
    expect(next.started, isFalse);
  });
  testWidgets('turn, pause, resume and reset in phone and desktop layouts',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final clock = FocusClock();
    final ctrl = AppController();
    addTearDown(clock.dispose);
    addTearDown(ctrl.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FocusPage(clock: clock, controller: ctrl, wide: false))));
    expect(find.byType(FocusGlass), findsOneWidget);
    Rect actionBounds() {
      final bounds = tester.getRect(find.byKey(const ValueKey('focusActions')));
      expect(bounds.center.dx, tester.getCenter(find.byType(FocusGlass)).dx);
      expect(bounds.center.dx, tester.getCenter(find.text(clock.label)).dx);
      final label = clock.running
          ? '暂停'
          : clock.started
              ? '继续'
              : '开始';
      expect(
          tester
              .getCenter(
                  clock.started ? find.byTooltip(label) : find.text(label))
              .dx,
          bounds.center.dx);
      return bounds;
    }

    final idle = actionBounds();
    expect(tester.getCenter(find.byType(PopupMenuButton<String>)).dx,
        idle.center.dx);
    expect(find.text('自定义'), findsNothing);
    expect(find.text('重置'), findsNothing);
    expect(find.byTooltip('计时设置'), findsNothing);
    expect(tester.getCenter(find.text('自由专注')).dy,
        lessThan(tester.getCenter(find.text('25:00')).dy));
    await tester.tap(find.text('自由专注'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自由专注').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('25:00'));
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedButton<bool>), findsNothing);

    await tester.tap(find.text('45 分'));
    await tester.pumpAndSettle();
    expect(clock.label, '45:00');
    await tester.tap(find.text('45:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '0');
    await tester.enterText(find.byType(TextField).last, '12');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    expect(clock.label, '00:12');
    await tester.tap(find.text('开始'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 390));
    expect(clock.turning, true);
    expect(clock.deadline, isNull);
    await tester.pump(const Duration(milliseconds: 410));
    expect(clock.running, true);
    expect(clock.turns, 1);
    expect(actionBounds(), idle);
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    expect(actionBounds(), idle);
    final left = clock.left;
    await tester.pump(const Duration(seconds: 3));
    expect(clock.left, left);
    tester.view.physicalSize = const Size(920, 500);
    await tester.pumpAndSettle();
    final desktop = actionBounds();
    await tester.tap(find.byTooltip('继续'));
    await tester.pump();
    expect(clock.turns, 1);
    expect(clock.running, true);
    expect(actionBounds(), desktop);
    await tester.tap(find.byTooltip('重置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    expect(clock.label, '00:12');
    expect(clock.started, false);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('Android starts only on upward swipe and uses buttons after flip',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final clock = FocusClock();
    final ctrl = AppController();
    addTearDown(clock.dispose);
    addTearDown(ctrl.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FocusPage(clock: clock, controller: ctrl, wide: false))));
    final glass = find.byType(FocusGlass);
    expect(find.text('开始'), findsNothing);
    expect(find.text('选择任务'), findsOneWidget);
    expect(find.byTooltip('音乐'), findsNothing);
    for (final d in [
      const Offset(0, 100),
      const Offset(130, 0),
      const Offset(0, -17)
    ]) {
      await tester.drag(glass, d);
      await tester.pumpAndSettle();
      expect(clock.started, isFalse);
    }
    await tester.drag(glass, const Offset(0, -130));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 390));
    expect(clock.turning, isTrue);
    expect(find.byTooltip('音乐'), findsNothing);
    await tester.pump(const Duration(milliseconds: 410));
    expect(clock.running, isTrue);
    expect(find.byTooltip('音乐'), findsOneWidget);
    await tester.drag(glass, const Offset(0, 130));
    expect(clock.running, isTrue);
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    expect(clock.running, isFalse);
    await tester.tap(find.byTooltip('继续'));
    await tester.pump();
    expect(clock.turns, 1);
    await tester.tap(find.byTooltip('重置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('重置'));
    await tester.pumpAndSettle();
    expect(clock.started, isFalse);
    expect(find.byTooltip('音乐'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
