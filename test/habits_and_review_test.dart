import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/focus_session.dart';
import 'package:onschedule/models/habit_item.dart';
import 'package:onschedule/models/nav_module.dart';
import 'package:onschedule/models/review_models.dart';
import 'package:onschedule/models/synced_prefs.dart';
import 'package:onschedule/state/app_controller.dart';
import 'package:onschedule/widgets/habit_view.dart';
import 'package:onschedule/widgets/review_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('HabitItem computes streaks, month count and merges check-ins', () {
    final now = DateTime(2026, 12, 30, 12, 0);
    final h1 = HabitItem(
      id: 'h1',
      title: '喝水',
      emoji: '💧',
      checkIns: {'2026-12-28', '2026-12-29', '2026-12-30'},
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 30, 1),
    );
    expect(h1.currentStreak(now), 3);
    expect(h1.bestStreak, 3);
    expect(h1.monthCheckCount(2026, 12), 3);

    final h1Remote = h1.copyWith(
      checkIns: {'2026-12-25', '2026-12-29'},
      updatedAt: DateTime.utc(2026, 12, 30, 2),
    );
    final merged = HabitItem.merge([h1], [h1Remote]);
    expect(merged.single.checkIns, containsAll(['2026-12-25', '2026-12-28', '2026-12-29', '2026-12-30']));
  });

  test('FocusSessionRecord, MoodCheckIn and SyncedPrefs round-trip JSON', () {
    final s = FocusSessionRecord(
      id: 's1',
      taskTitle: '读论文',
      startedAt: DateTime.utc(2026, 12, 30, 9, 0),
      durationSeconds: 1500,
      updatedAt: DateTime.utc(2026, 12, 30, 9, 25),
    );
    expect(FocusSessionRecord.fromJson(s.toJson()).minutes, 25);

    final m = MoodCheckIn(
      date: '2026-12-30',
      emoji: '🔥',
      updatedAt: DateTime.utc(2026, 12, 30, 22, 0),
    );
    expect(MoodCheckIn.fromJson(m.toJson()).emoji, '🔥');

    final prefs = SyncedPrefs(
      enabledModuleNames: ['tasks', 'habits', 'settings'],
      taskConfettiEnabled: false,
      calendarDefaultWeekly: true,
      matrixDefaultRange: 'week',
      focusDurationSeconds: 2100,
      breakDurationSeconds: 600,
      autoStartBreak: true,
      focusStopwatchDefault: true,
      eveningCheckInEnabled: false,
      periodicReviewEnabled: false,
      updatedAt: DateTime.utc(2026, 12, 30, 12, 0),
    );
    final restored = SyncedPrefs.fromJson(prefs.toJson());
    expect(restored.taskConfettiEnabled, isFalse);
    expect(restored.calendarDefaultWeekly, isTrue);
    expect(restored.matrixDefaultRange, 'week');
    expect(restored.focusDurationSeconds, 2100);
    expect(restored.autoStartBreak, isTrue);
    expect(restored.focusStopwatchDefault, isTrue);
    expect(NavModuleConfig.fromNames(restored.enabledModuleNames),
        contains(NavModule.habits));
  });

  testWidgets('HabitView displays habit card and PeriodicReviewPage tabs work',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController();
    addTearDown(ctrl.dispose);
    await ctrl.saveHabit(
      HabitItem(
        id: 'h1',
        title: '跑步',
        emoji: '🏃',
        checkIns: {HabitItem.dateKey(DateTime.now())},
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    await tester.pumpWidget(MaterialApp(home: HabitView(controller: ctrl)));
    await tester.pumpAndSettle();
    expect(find.text('跑步'), findsOneWidget);
    expect(find.text('🔥 连续 1 天'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(home: PeriodicReviewPage(controller: ctrl)),
    );
    await tester.pumpAndSettle();
    expect(find.text('周报'), findsOneWidget);
    expect(find.text('月报'), findsOneWidget);
    expect(find.text('年报'), findsOneWidget);
    await tester.tap(find.text('月报'));
    await tester.pumpAndSettle();
    expect(find.text('心情分布'), findsOneWidget);
  });
}
