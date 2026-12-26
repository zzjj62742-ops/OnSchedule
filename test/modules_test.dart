import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/data/countdown_store.dart';
import 'package:onschedule/models/countdown_item.dart';
import 'package:onschedule/models/nav_module.dart';
import 'package:onschedule/state/app_controller.dart';
import 'package:onschedule/widgets/countdown_view.dart';
import 'package:onschedule/widgets/eisenhower_matrix_view.dart';
import 'package:onschedule/widgets/module_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('NavModuleConfig keeps tasks required and round-trips names', () {
    final normalized = NavModuleConfig.normalize([
      NavModule.matrix,
      NavModule.countdown,
      NavModule.matrix,
    ]);
    expect(normalized, [
      NavModule.tasks,
      NavModule.matrix,
      NavModule.countdown,
    ]);

    final disabled = NavModuleConfig.disabledFor(normalized);
    expect(disabled.contains(NavModule.calendar), isTrue);
    expect(disabled.contains(NavModule.matrix), isFalse);

    final roundTrip = NavModuleConfig.fromNames(
      NavModuleConfig.toNames(normalized),
    );
    expect(roundTrip, normalized);
  });

  test('CountdownItem computes daysDelta and yearly rollover safely', () {
    final now = DateTime(2026, 12, 27);
    final future = CountdownItem(
      id: 'c1',
      title: '春节',
      targetDate: DateTime(2027, 2, 6),
      updatedAt: DateTime.utc(2026, 12, 27),
    );
    expect(future.daysDelta(now), 41);

    final today = future.copyWith(targetDate: DateTime(2026, 12, 27));
    expect(today.daysDelta(now), 0);

    final past = future.copyWith(targetDate: DateTime(2026, 12, 20));
    expect(past.daysDelta(now), -7);

    final leapYearly = CountdownItem(
      id: 'c2',
      title: '闰年纪念日',
      targetDate: DateTime(2024, 2, 29),
      repeatYearly: true,
      updatedAt: DateTime.utc(2026, 12, 27),
    );
    // In non-leap 2027, Feb 29 clamps to Feb 28.
    expect(
      leapYearly.effectiveTargetDate(now),
      DateTime(2027, 2, 28),
    );
  });

  test('CountdownStore persists and merges by updatedAt', () async {
    SharedPreferences.setMockInitialValues({});
    final empty = await CountdownStore.loadAll();
    expect(empty, isEmpty);
    final oldItem = CountdownItem(
      id: 'a',
      title: '旧标题',
      targetDate: DateTime(2027, 1, 1),
      updatedAt: DateTime.utc(2026, 12, 1),
    );
    // Ensure empty loadAll() returns a mutable list rather than const [].
    empty.add(oldItem);
    expect(empty.length, 1);

    final newItem = oldItem.copyWith(
      title: '新标题',
      updatedAt: DateTime.utc(2026, 12, 20),
    );
    final merged = CountdownStore.merge([oldItem], [newItem]);
    expect(merged.single.title, '新标题');

    await CountdownStore.replaceAll(merged);
    final loaded = await CountdownStore.loadAll();
    expect(loaded.single.title, '新标题');
  });

  testWidgets('EisenhowerMatrixView renders all four quadrants', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController();
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: EisenhowerMatrixView(
          controller: ctrl,
          onSelectTask: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('重要且紧急'), findsOneWidget);
    expect(find.text('重要不紧急'), findsOneWidget);
    expect(find.text('不重要但紧急'), findsOneWidget);
    expect(find.text('不重要不紧急'), findsOneWidget);
  });

  testWidgets('CountdownView renders saved countdown card', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController();
    addTearDown(ctrl.dispose);
    final target = DateTime.now().add(const Duration(days: 10));
    await ctrl.saveCountdown(
      CountdownItem(
        id: 'spring',
        title: '测试倒数日',
        targetDate: DateTime(target.year, target.month, target.day),
        emoji: '🧧',
        updatedAt: DateTime.now().toUtc(),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CountdownView(controller: ctrl, wide: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('测试倒数日'), findsOneWidget);
    expect(find.text('剩余天数'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('ModuleSettingsPage enables disabled modules', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController();
    addTearDown(ctrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ModuleSettingsPage(controller: ctrl),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(ctrl.enabledModules.contains(NavModule.matrix), isFalse);
    expect(find.text('四象限'), findsOneWidget);
    expect(find.text('倒数纪念日'), findsOneWidget);

    final addButtons = find.byIcon(Icons.add_circle_rounded);
    expect(addButtons, findsNWidgets(2));
    await tester.tap(addButtons.first);
    await tester.pumpAndSettle();

    expect(ctrl.enabledModules.contains(NavModule.matrix), isTrue);
  });
}
