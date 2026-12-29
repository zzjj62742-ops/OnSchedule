import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/data/holiday_prefs_store.dart';
import 'package:onschedule/models/countdown_item.dart';
import 'package:onschedule/models/holiday_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('has two finalized categories with 8 public holidays and 14 common festivals', () {
    expect(
      HolidayEngine.specsForCategory(HolidayCategory.publicHoliday).length,
      8,
    );
    expect(
      HolidayEngine.specsForCategory(HolidayCategory.commonFestival).length,
      14,
    );
    expect(HolidayEngine.isPublicHolidayId('builtin_holiday_labor'), isTrue);
    expect(HolidayEngine.isPublicHolidayId('builtin_festival_qixi'), isFalse);
  });

  test('default lead days are 7 days for public holidays and 3 days for common festivals', () {
    final defaults = HolidayPreferences.defaults();
    expect(defaults.publicHolidayLeadDays, [7]);
    expect(defaults.commonFestivalLeadDays, [3]);
  });

  test('resolves Mothers Day, Fathers Day, and Dongzhi cleanly', () {
    final mothers = HolidayEngine.specById('builtin_festival_mothers')!;
    final fathers = HolidayEngine.specById('builtin_festival_fathers')!;
    final dongzhi = HolidayEngine.specById('builtin_festival_dongzhi')!;

    expect(
      HolidayEngine.resolveSpecDate(mothers, DateTime(2026, 1, 1)),
      DateTime(2026, 5, 10),
    );
    expect(
      HolidayEngine.resolveSpecDate(fathers, DateTime(2026, 1, 1)),
      DateTime(2026, 6, 21),
    );
    final dz = HolidayEngine.resolveSpecDate(dongzhi, DateTime(2026, 1, 1));
    expect(dz.month, 12);
    expect(dz.day, inInclusiveRange(21, 23));
  });

  test('todayBanner celebrates public holidays with 享受假期吧', () {
    final prefs = HolidayPreferences(
      showPublicHolidays: true,
      showCommonFestivals: true,
      updatedAt: DateTime.utc(2026, 5, 1),
    );
    final labor = HolidayEngine.todayBanner(DateTime(2026, 5, 1, 10, 0), prefs);
    expect(labor, isNotNull);
    expect(labor!.title, contains('享受假期吧'));

    final soon = HolidayEngine.todayBanner(DateTime(2026, 4, 29, 10, 0), prefs);
    expect(soon, isNotNull);
    expect(soon!.title, contains('劳动节'));
  });

  test('calendarDecoration overlays personal countdowns, festivals, and solar terms', () {
    final prefs = HolidayPreferences(
      showPublicHolidays: true,
      showCommonFestivals: true,
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    final personal = [
      CountdownItem(
        id: 'p1',
        title: '妈妈生日',
        targetDate: DateTime(2026, 5, 1),
        repeatYearly: true,
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    ];
    final deco = HolidayEngine.calendarDecoration(
      DateTime(2026, 5, 1),
      prefs,
      personal,
    );
    expect(deco.subLabel, '妈妈生日');
    expect(deco.isHighlight, isTrue);
    expect(deco.dayCountdowns.single.id, 'p1');
  });

  test('HolidayPreferences migrates legacy flags and merges by updatedAt', () async {
    SharedPreferences.setMockInitialValues({
      'countdown_show_public_holidays_v1': true,
      'countdown_show_important_festivals_v1': true,
    });
    final migrated = await HolidayPrefsStore.load();
    expect(migrated.showPublicHolidays, isTrue);
    expect(migrated.showCommonFestivals, isTrue);

    final newer = migrated.copyWith(
      publicHolidayLeadDays: const [7, 1, 0],
      disabledIds: {'builtin_festival_christmas'},
      overrides: {
        'builtin_holiday_national':
            const HolidayOverride(isPinned: true, notes: '买高铁票'),
      },
      updatedAt: DateTime.utc(2026, 12, 30, 3, 0),
    );
    await HolidayPrefsStore.save(newer);
    final reloaded = await HolidayPrefsStore.load();
    expect(reloaded.publicHolidayLeadDays, [7, 1, 0]);
    expect(reloaded.disabledIds, contains('builtin_festival_christmas'));
    expect(reloaded.overrides['builtin_holiday_national']?.notes, '买高铁票');
    expect(HolidayPreferences.merge(migrated, reloaded).updatedAt, newer.updatedAt);
  });
}
