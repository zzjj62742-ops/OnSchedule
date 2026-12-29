import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/data/countdown_store.dart';
import 'package:onschedule/models/countdown_item.dart';
import 'package:onschedule/models/nav_module.dart';
import 'package:onschedule/state/app_controller.dart';
import 'package:onschedule/widgets/countdown_date_picker.dart';
import 'package:onschedule/widgets/countdown_detail_page.dart';
import 'package:onschedule/widgets/countdown_view.dart';
import 'package:onschedule/widgets/eisenhower_matrix_view.dart';
import 'package:onschedule/widgets/module_settings_page.dart';
import 'package:onschedule/widgets/widget_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('NavModuleConfig keeps tasks and settings required and round-trips names',
      () {
    expect(NavModule.tasks.isRequired, isTrue);
    expect(NavModule.settings.isRequired, isTrue);
    final normalized = NavModuleConfig.normalize([
      NavModule.matrix,
      NavModule.countdown,
      NavModule.matrix,
    ]);
    expect(normalized, [
      NavModule.tasks,
      NavModule.matrix,
      NavModule.countdown,
      NavModule.settings,
    ]);

    // Settings is always forced to the end even if passed first.
    expect(
      NavModuleConfig.normalize([
        NavModule.settings,
        NavModule.tasks,
        NavModule.matrix,
      ]),
      [NavModule.tasks, NavModule.matrix, NavModule.settings],
    );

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
    expect(leapYearly.effectiveTargetDate(now), DateTime(2027, 2, 28));
  });

  test('CountdownItem lunar conversion and yearly recurrence work', () {
    // 2027-02-06 is Lunar 2027 正月初一 (Spring Festival).
    final spring2027 = CountdownItem.lunarToSolar(2027, 1, 1);
    expect(spring2027, DateTime(2027, 2, 6));
    final info = CountdownItem.solarToLunar(DateTime(2027, 2, 6));
    expect(info.month, 1);
    expect(info.day, 1);
    expect(info.leap, isFalse);
    expect(info.label, contains('正月'));

    // 除夕 (12/30) clamps cleanly even in 29-day 腊月 years.
    final eveItem = CountdownItem(
      id: 'eve',
      title: '除夕',
      targetDate: DateTime(2027, 2, 5),
      lunarMonth: 12,
      lunarDay: 30,
      repeatYearly: true,
      updatedAt: DateTime.utc(2026, 12, 27),
    );
    final nextEve = eveItem.effectiveTargetDate(DateTime(2026, 12, 27));
    expect(nextEve.isAfter(DateTime(2026, 12, 27)), isTrue);
  });

  test('CountdownItem breakdown phases and 6-slot clock formatting', () {
    final futureParts = CountdownItem.decompose(
      DateTime(2026, 12, 27, 10, 0, 0),
      DateTime(2027, 1, 3, 12, 30, 15),
    );
    expect(futureParts.years, 0);
    expect(futureParts.months, 0);
    expect(futureParts.days, 7);
    expect(futureParts.hours, 2);
    expect(futureParts.minutes, 30);
    expect(futureParts.seconds, 15);
    expect(futureParts.formatSlots(), ['----', '--', '07', '02', '30', '15']);

    // Zero between non-zero slots renders as 00, not dashes.
    const gap = TimeParts(
      years: 0,
      months: 0,
      days: 2,
      hours: 0,
      minutes: 0,
      seconds: 30,
    );
    expect(gap.formatSlots(), ['----', '--', '02', '00', '00', '30']);

    final item = CountdownItem(
      id: 'p1',
      title: '考试',
      targetDate: DateTime(2026, 12, 27),
      targetHour: 9,
      targetMinute: 0,
      updatedAt: DateTime.utc(2026, 12, 27),
    );
    expect(
      item.breakdownAt(DateTime(2026, 12, 27, 8, 0)).phase,
      CountdownPhase.future,
    );
    expect(
      item.breakdownAt(DateTime(2026, 12, 27, 10, 0)).phase,
      CountdownPhase.today,
    );
    expect(
      item.breakdownAt(DateTime(2026, 12, 28, 10, 0)).phase,
      CountdownPhase.past,
    );
  });

  test('CountdownItem JSON round-trips new fields and legacy v5.3.0 JSON', () {
    final full = CountdownItem(
      id: 'j1',
      title: '生日',
      targetDate: DateTime(2027, 5, 10),
      targetHour: 18,
      targetMinute: 30,
      lunarMonth: 4,
      lunarDay: 5,
      lunarLeap: false,
      emoji: '🎂',
      colorHue: 340.0,
      tags: const ['纪念日', '生日'],
      repeatYearly: true,
      isPinned: true,
      notes: '订蛋糕',
      updatedAt: DateTime.utc(2026, 12, 27),
    );
    final decoded = CountdownItem.fromJson(full.toJson());
    expect(decoded.targetHour, 18);
    expect(decoded.targetMinute, 30);
    expect(decoded.lunarMonth, 4);
    expect(decoded.lunarDay, 5);
    expect(decoded.colorHue, 340.0);
    expect(decoded.tags, ['纪念日', '生日']);
    expect(decoded.notes, '订蛋糕');

    // Legacy v5.3.0 JSON with colorValue instead of colorHue.
    final legacy = CountdownItem.fromJson({
      'id': 'old',
      'title': '旧记录',
      'targetDate': '2027-01-01',
      'emoji': '🎉',
      'colorValue': 0xFFE55353,
      'repeatYearly': true,
      'isPinned': false,
      'notes': '',
      'updatedAt': 1000,
    });
    expect(legacy.colorHue, isNotNull);
    expect(legacy.hasTime, isFalse);
    expect(legacy.isLunar, isFalse);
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

  testWidgets('CountdownView shows hero card without duplicate and hides notes',
      (tester) async {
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
        tags: const ['假期'],
        notes: '这段备注只在详情页显示',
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
    expect(find.text('这段备注只在详情页显示'), findsNothing);
    expect(find.text('时'), findsWidgets);
    expect(find.text('分'), findsWidgets);
    expect(find.text('秒'), findsWidgets);
    expect(find.text('年'), findsNothing);
    expect(find.text('月'), findsNothing);
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  test('CountdownItem.formatDayTimeSlotsAt uses total days and HH:mm:ss', () {
    final stamp = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final past = CountdownItem(
      id: 'past',
      title: '纪念日',
      targetDate: DateTime(2023, 10, 21),
      updatedAt: stamp,
    );
    expect(
      past.formatDayTimeSlotsAt(DateTime(2026, 12, 30, 3, 15, 14)),
      ['1166', '03', '15', '14'],
    );

    final future = CountdownItem(
      id: 'future',
      title: '春节',
      targetDate: DateTime(2027, 2, 6),
      updatedAt: stamp,
    );
    expect(
      future.formatDayTimeSlotsAt(DateTime(2026, 12, 30, 3, 15, 14)),
      ['37', '20', '44', '46'],
    );

    final sameDay = CountdownItem(
      id: 'today',
      title: '晚间活动',
      targetDate: DateTime(2026, 12, 30),
      targetHour: 8,
      targetMinute: 27,
      updatedAt: stamp,
    );
    expect(
      sameDay.formatDayTimeSlotsAt(DateTime(2026, 12, 30, 3, 14, 26)),
      ['00', '05', '12', '34'],
    );
  });

  testWidgets('CountdownDetailPage shows 6-slot clock and notes',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController();
    addTearDown(ctrl.dispose);
    final target = DateTime.now().add(const Duration(days: 5));
    await ctrl.saveCountdown(
      CountdownItem(
        id: 'detail1',
        title: '详情测试',
        targetDate: DateTime(target.year, target.month, target.day),
        notes: '仅详情可见备注',
        updatedAt: DateTime.now().toUtc(),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CountdownDetailPage(
          controller: ctrl,
          countdownId: 'detail1',
          onEdit: (_) async {},
          onDelete: (_) async => false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('详情测试'), findsOneWidget);
    expect(find.text('仅详情可见备注'), findsOneWidget);
    expect(find.text('编辑'), findsOneWidget);
  });

  testWidgets('WidgetSettingsPage binds countdown by ID with fallback',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController();
    addTearDown(ctrl.dispose);
    final d1 = DateTime.now().add(const Duration(days: 3));
    final d2 = DateTime.now().add(const Duration(days: 20));
    await ctrl.saveCountdown(
      CountdownItem(
        id: 'c1',
        title: '较近',
        targetDate: DateTime(d1.year, d1.month, d1.day),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    await ctrl.saveCountdown(
      CountdownItem(
        id: 'c2',
        title: '指定绑定',
        targetDate: DateTime(d2.year, d2.month, d2.day),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    expect(ctrl.widgetCountdown?.id, 'c1');

    await ctrl.setWidgetCountdownId('c2');
    expect(ctrl.widgetCountdown?.id, 'c2');

    // Editing the bound countdown keeps its ID binding intact.
    await ctrl.saveCountdown(
      ctrl.countdowns.firstWhere((c) => c.id == 'c2').copyWith(title: '改名后'),
    );
    expect(ctrl.widgetCountdown?.title, '改名后');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: WidgetSettingsPage(controller: ctrl),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('倒数日小组件'), findsOneWidget);
    expect(find.text('待办清单小组件'), findsOneWidget);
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

  testWidgets('ModuleSettingsPage reorders modules via arrow buttons',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController();
    addTearDown(ctrl.dispose);
    final original = List<NavModule>.from(ctrl.enabledModules);
    expect(original.length, greaterThanOrEqualTo(3));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ModuleSettingsPage(controller: ctrl),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Move the second module up to index 0.
    final upButtons = find.byIcon(Icons.arrow_upward_rounded);
    await tester.tap(upButtons.at(1));
    await tester.pumpAndSettle();

    expect(ctrl.enabledModules[0], original[1]);
    expect(ctrl.enabledModules[1], original[0]);
  });

  testWidgets('showCountdownDatePicker edits year, month, day from left panel',
      (tester) async {
    DateTime? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                picked = await showCountdownDatePicker(
                  context: context,
                  initialDate: DateTime(2027, 1, 26),
                  firstDate: DateTime(2020, 1, 1),
                  lastDate: DateTime(2035, 12, 31),
                );
              },
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('OPEN'));
    await tester.pumpAndSettle();

    expect(find.text('2027年'), findsOneWidget);
    expect(find.text('1月'), findsOneWidget);
    expect(find.text('26日'), findsOneWidget);
    expect(find.text('周二'), findsOneWidget);
    expect(find.text('2027年1月'), findsNothing);
    expect(find.byIcon(Icons.edit), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);

    await tester.tap(find.text('2027年'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2028'));
    await tester.pumpAndSettle();
    expect(find.text('2028年'), findsOneWidget);

    // Selecting a year flows directly into the month grid (no need to tap 1月).
    await tester.tap(find.text('5月'));
    await tester.pumpAndSettle();
    expect(find.text('5月'), findsOneWidget);

    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(picked, DateTime(2028, 5, 15));
  });

  test('Countdown holiday switches and streamlined tag presets', () async {
    SharedPreferences.setMockInitialValues({});
    expect(CountdownItem.tagPresets, ['假期', '节日', '纪念日', '生日']);

    final ctrl = AppController();
    addTearDown(ctrl.dispose);
    expect(ctrl.countdowns, isEmpty);

    await ctrl.setShowPublicHolidays(true);
    expect(ctrl.countdowns.any((c) => c.title == '春节'), isTrue);
    expect(ctrl.countdowns.any((c) => c.title == '清明节'), isTrue);
    expect(ctrl.countdowns.any((c) => c.title == '圣诞节'), isFalse);

    await ctrl.setShowImportantFestivals(true);
    expect(ctrl.countdowns.any((c) => c.title == '圣诞节'), isTrue);
    expect(ctrl.countdowns.any((c) => c.title == '元宵节'), isTrue);

    await ctrl.setShowPublicHolidays(false);
    expect(ctrl.countdowns.any((c) => c.title == '春节'), isFalse);
    expect(ctrl.countdowns.any((c) => c.title == '圣诞节'), isTrue);

    await ctrl.setShowImportantFestivals(false);
    expect(ctrl.countdowns, isEmpty);
  });
}
