import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tickflow/state/app_controller.dart';
import 'package:tickflow/widgets/focus_timer.dart';
import 'package:tickflow/widgets/focus_glass.dart';

void main() {
  test('independent durations persist and invalid values have no effect',
      () async {
    SharedPreferences.setMockInitialValues({});
    final first = FocusClock();
    addTearDown(first.dispose);
    await first.configure(const Duration(minutes: 32, seconds: 15));
    first.reset(true);
    await first.configure(const Duration(seconds: 30));
    await first.configure(Duration.zero);
    await first.configure(const Duration(minutes: 181));
    final next = FocusClock();
    addTearDown(next.dispose);
    await next.loadDurations();
    expect(next.label, '32:15');
    next.reset(true);
    expect(next.label, '00:30');
  });
  testWidgets('turn, pause, resume and reset in phone and desktop layouts',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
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
      expect(tester.getCenter(find.text(label)).dx,
          tester.getCenter(find.text(clock.label)).dx);
      return bounds;
    }

    final idle = actionBounds();
    expect(find.text('自定义'), findsNothing);
    expect(find.byTooltip('重置'), findsNothing);
    await tester.tap(find.byTooltip('计时设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('休息'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 分'));
    await tester.pumpAndSettle();
    expect(clock.label, '10:00');
    await tester.tap(find.text('专注'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('25:00'));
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
    await tester.tap(find.text('暂停'));
    await tester.pumpAndSettle();
    expect(actionBounds(), idle);
    final left = clock.left;
    await tester.pump(const Duration(seconds: 3));
    expect(clock.left, left);
    tester.view.physicalSize = const Size(920, 500);
    await tester.pumpAndSettle();
    final desktop = actionBounds();
    await tester.tap(find.text('继续'));
    await tester.pump();
    expect(clock.turns, 1);
    expect(clock.running, true);
    expect(actionBounds(), desktop);
    await tester.tap(find.byTooltip('重置'));
    await tester.pumpAndSettle();
    expect(clock.label, '00:12');
    expect(clock.started, false);
    await tester.pumpWidget(const SizedBox());
  });
}
