import 'package:flutter/material.dart';
import 'package:lunar/lunar.dart';

/// Which side of the target date/time "now" falls on.
enum CountdownPhase {
  future,
  today,
  past,
}

enum CountdownRepeatMode {
  none,
  yearly,
  monthly,
  everyNDays,
}

/// Calendar-stepped duration breakdown for a countdown/anniversary.
///
/// Years, months, and days use real calendar arithmetic (handling 28/29/30/31
/// day months and leap years), while hours, minutes, and seconds are the
/// remaining elapsed clock time.
class TimeParts {
  final int years;
  final int months;
  final int days;
  final int hours;
  final int minutes;
  final int seconds;

  const TimeParts({
    required this.years,
    required this.months,
    required this.days,
    required this.hours,
    required this.minutes,
    required this.seconds,
  });

  static const TimeParts zero = TimeParts(
    years: 0,
    months: 0,
    days: 0,
    hours: 0,
    minutes: 0,
    seconds: 0,
  );

  static const List<int> _slotWidths = [4, 2, 2, 2, 2, 2];

  /// Formats into 6 slots `[yyyy, MM, dd, HH, mm, ss]`.
  ///
  /// Leading zero slots are replaced with dashes (`----` / `--`). Once a
  /// non-zero slot appears, subsequent zero slots display padded zeros (`00`).
  /// If all slots are zero, seconds displays `00` so the clock is never blank.
  List<String> formatSlots() {
    final values = [years, months, days, hours, minutes, seconds];
    var leading = true;
    final out = <String>[];
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      final w = _slotWidths[i];
      if (v != 0) leading = false;
      if (leading && i < values.length - 1) {
        out.add('-' * w);
      } else {
        final s = v.toString();
        out.add(s.length >= w ? s : s.padLeft(w, '0'));
      }
    }
    return out;
  }
}

class CountdownBreakdown {
  final CountdownPhase phase;
  final TimeParts parts;
  final DateTime effectiveTarget;
  final int daysDelta;

  const CountdownBreakdown({
    required this.phase,
    required this.parts,
    required this.effectiveTarget,
    required this.daysDelta,
  });
}

class CountdownPreset {
  final String title;
  final String emoji;
  final bool isLunar;
  final int month;
  final int day;
  final String tag;
  final double colorHue;

  const CountdownPreset({
    required this.title,
    required this.emoji,
    required this.isLunar,
    required this.month,
    required this.day,
    required this.tag,
    required this.colorHue,
  });
}

class CountdownItem {
  final String id;
  final String title;

  /// Local calendar date (year/month/day only, never UTC instant).
  final DateTime targetDate;

  /// Optional local time of day. When null, the event is all-day (00:00).
  final int? targetHour;
  final int? targetMinute;

  /// Optional lunar date (1..12, 1..30, leap flag) stored alongside [targetDate].
  final int? lunarMonth;
  final int? lunarDay;
  final bool lunarLeap;

  final String emoji;

  /// Adaptive hue in degrees `[0, 360)`. Null uses the active theme primary color.
  final double? colorHue;

  /// Free-form category tags (e.g. `假期`, `纪念日`, `考试`).
  final List<String> tags;

  final bool repeatYearly;
  final CountdownRepeatMode repeatMode;
  final int? repeatIntervalDays;
  final int? reminderDaysBefore;
  final bool isPinned;

  /// Free-form notes shown only on the detail screen to keep list cards clean.
  final String notes;

  final DateTime updatedAt;
  final bool isDeleted;

  const CountdownItem({
    required this.id,
    required this.title,
    required this.targetDate,
    this.targetHour,
    this.targetMinute,
    this.lunarMonth,
    this.lunarDay,
    this.lunarLeap = false,
    this.emoji = '📅',
    this.colorHue,
    this.tags = const [],
    this.repeatYearly = false,
    this.repeatMode = CountdownRepeatMode.none,
    this.repeatIntervalDays,
    this.reminderDaysBefore,
    this.isPinned = false,
    this.notes = '',
    required this.updatedAt,
    this.isDeleted = false,
  });

  bool get hasTime => targetHour != null && targetMinute != null;
  bool get isLunar => lunarMonth != null && lunarDay != null;
  bool get isBuiltIn => id.startsWith('builtin_');

  /// Compact first-row icons; tap `···` to expand [emojiPresets].
  static const List<String> quickEmojiPresets = [
    '📅',
    '🧧',
    '🎂',
    '❤️',
    '🎉',
  ];

  static const List<String> emojiPresets = [
    '🧧',
    '🎂',
    '🎓',
    '✈️',
    '❤️',
    '🎯',
    '📅',
    '🎉',
    '📚',
    '🏆',
    '🏮',
    '🐉',
    '🥮',
    '🌿',
    '🎄',
    '💕',
  ];

  static const List<double> huePresets = [
    225.0, // blue
    4.0, // red
    36.0, // amber
    152.0, // green
    268.0, // purple
    176.0, // teal
    340.0, // rose
    245.0, // indigo
  ];

  static const List<String> tagPresets = [
    '假期',
    '节日',
    '纪念日',
    '生日',
  ];

  static DateTime _nextSolar(DateTime today, int month, int day) {
    final candidate = DateTime(today.year, month, day);
    return candidate.isBefore(today)
        ? DateTime(today.year + 1, month, day)
        : candidate;
  }

  static DateTime _nextLunar(DateTime today, int lunarMonth, int lunarDay) {
    for (final y in [today.year - 1, today.year, today.year + 1, today.year + 2]) {
      final s = lunarToSolar(y, lunarMonth, lunarDay);
      if (s != null && !s.isBefore(today)) return s;
    }
    return today;
  }

  static DateTime _nextQingming(DateTime today) {
    for (final y in [today.year, today.year + 1, today.year + 2]) {
      try {
        final table = Solar.fromYmd(y, 4, 1).getLunar().getJieQiTable();
        final qm = table['清明'];
        if (qm != null) {
          final d = DateTime(qm.getYear(), qm.getMonth(), qm.getDay());
          if (!d.isBefore(today)) return d;
        }
      } catch (_) {}
    }
    return _nextSolar(today, 4, 5);
  }

  /// Built-in statutory public holidays (virtual, read-only).
  static List<CountdownItem> buildPublicHolidays(DateTime now) {
    final local = now.toLocal();
    final today = DateTime(local.year, local.month, local.day);
    final stamp = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return [
      CountdownItem(
        id: 'builtin_holiday_new_year',
        title: '元旦',
        targetDate: _nextSolar(today, 1, 1),
        emoji: '🎉',
        colorHue: 225.0,
        tags: const ['假期'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_holiday_eve',
        title: '除夕',
        targetDate: _nextLunar(today, 12, 30),
        lunarMonth: 12,
        lunarDay: 30,
        emoji: '🧨',
        colorHue: 0.0,
        tags: const ['假期'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_holiday_spring',
        title: '春节',
        targetDate: _nextLunar(today, 1, 1),
        lunarMonth: 1,
        lunarDay: 1,
        emoji: '🧧',
        colorHue: 4.0,
        tags: const ['假期'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_holiday_qingming',
        title: '清明节',
        targetDate: _nextQingming(today),
        emoji: '🌿',
        colorHue: 140.0,
        tags: const ['假期'],
        repeatYearly: false,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_holiday_labor',
        title: '劳动节',
        targetDate: _nextSolar(today, 5, 1),
        emoji: '🌿',
        colorHue: 152.0,
        tags: const ['假期'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_holiday_dragon_boat',
        title: '端午节',
        targetDate: _nextLunar(today, 5, 5),
        lunarMonth: 5,
        lunarDay: 5,
        emoji: '🐉',
        colorHue: 162.0,
        tags: const ['假期'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_holiday_mid_autumn',
        title: '中秋节',
        targetDate: _nextLunar(today, 8, 15),
        lunarMonth: 8,
        lunarDay: 15,
        emoji: '🥮',
        colorHue: 36.0,
        tags: const ['假期'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_holiday_national',
        title: '国庆节',
        targetDate: _nextSolar(today, 10, 1),
        emoji: '🇨🇳',
        colorHue: 4.0,
        tags: const ['假期'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
    ];
  }

  /// Built-in non-holiday important festivals (virtual, read-only).
  static List<CountdownItem> buildImportantFestivals(DateTime now) {
    final local = now.toLocal();
    final today = DateTime(local.year, local.month, local.day);
    final stamp = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return [
      CountdownItem(
        id: 'builtin_festival_lantern',
        title: '元宵节',
        targetDate: _nextLunar(today, 1, 15),
        lunarMonth: 1,
        lunarDay: 15,
        emoji: '🏮',
        colorHue: 24.0,
        tags: const ['节日'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_festival_valentine',
        title: '情人节',
        targetDate: _nextSolar(today, 2, 14),
        emoji: '❤️',
        colorHue: 348.0,
        tags: const ['节日'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_festival_children',
        title: '儿童节',
        targetDate: _nextSolar(today, 6, 1),
        emoji: '🎈',
        colorHue: 196.0,
        tags: const ['节日'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_festival_qixi',
        title: '七夕',
        targetDate: _nextLunar(today, 7, 7),
        lunarMonth: 7,
        lunarDay: 7,
        emoji: '💕',
        colorHue: 340.0,
        tags: const ['节日'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_festival_double_ninth',
        title: '重阳节',
        targetDate: _nextLunar(today, 9, 9),
        lunarMonth: 9,
        lunarDay: 9,
        emoji: '🌼',
        colorHue: 42.0,
        tags: const ['节日'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
      CountdownItem(
        id: 'builtin_festival_christmas',
        title: '圣诞节',
        targetDate: _nextSolar(today, 12, 25),
        emoji: '🎄',
        colorHue: 152.0,
        tags: const ['节日'],
        repeatYearly: true,
        updatedAt: stamp,
      ),
    ];
  }

  static const List<CountdownPreset> holidayPresets = [
    CountdownPreset(
      title: '春节',
      emoji: '🧧',
      isLunar: true,
      month: 1,
      day: 1,
      tag: '假期',
      colorHue: 4.0,
    ),
    CountdownPreset(
      title: '元宵节',
      emoji: '🏮',
      isLunar: true,
      month: 1,
      day: 15,
      tag: '节日',
      colorHue: 24.0,
    ),
    CountdownPreset(
      title: '端午节',
      emoji: '🐉',
      isLunar: true,
      month: 5,
      day: 5,
      tag: '假期',
      colorHue: 152.0,
    ),
    CountdownPreset(
      title: '七夕',
      emoji: '💕',
      isLunar: true,
      month: 7,
      day: 7,
      tag: '纪念日',
      colorHue: 340.0,
    ),
    CountdownPreset(
      title: '中秋节',
      emoji: '🥮',
      isLunar: true,
      month: 8,
      day: 15,
      tag: '假期',
      colorHue: 36.0,
    ),
    CountdownPreset(
      title: '重阳节',
      emoji: '🌼',
      isLunar: true,
      month: 9,
      day: 9,
      tag: '节日',
      colorHue: 42.0,
    ),
    CountdownPreset(
      title: '除夕',
      emoji: '🧨',
      isLunar: true,
      month: 12,
      day: 30,
      tag: '假期',
      colorHue: 0.0,
    ),
    CountdownPreset(
      title: '元旦',
      emoji: '🎉',
      isLunar: false,
      month: 1,
      day: 1,
      tag: '假期',
      colorHue: 225.0,
    ),
    CountdownPreset(
      title: '情人节',
      emoji: '❤️',
      isLunar: false,
      month: 2,
      day: 14,
      tag: '纪念日',
      colorHue: 348.0,
    ),
    CountdownPreset(
      title: '劳动节',
      emoji: '🌿',
      isLunar: false,
      month: 5,
      day: 1,
      tag: '假期',
      colorHue: 140.0,
    ),
    CountdownPreset(
      title: '儿童节',
      emoji: '🎈',
      isLunar: false,
      month: 6,
      day: 1,
      tag: '节日',
      colorHue: 196.0,
    ),
    CountdownPreset(
      title: '国庆节',
      emoji: '🇨🇳',
      isLunar: false,
      month: 10,
      day: 1,
      tag: '假期',
      colorHue: 4.0,
    ),
    CountdownPreset(
      title: '圣诞节',
      emoji: '🎄',
      isLunar: false,
      month: 12,
      day: 25,
      tag: '节日',
      colorHue: 152.0,
    ),
  ];

  static const List<String> lunarMonthNames = [
    '正月',
    '二月',
    '三月',
    '四月',
    '五月',
    '六月',
    '七月',
    '八月',
    '九月',
    '十月',
    '冬月',
    '腊月',
  ];

  static const List<String> lunarDayNames = [
    '初一',
    '初二',
    '初三',
    '初四',
    '初五',
    '初六',
    '初七',
    '初八',
    '初九',
    '初十',
    '十一',
    '十二',
    '十三',
    '十四',
    '十五',
    '十六',
    '十七',
    '十八',
    '十九',
    '二十',
    '廿一',
    '廿二',
    '廿三',
    '廿四',
    '廿五',
    '廿六',
    '廿七',
    '廿八',
    '廿九',
    '三十',
  ];

  static int _daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  /// Returns the leap month number (`1..12`) for [lunarYear], or `0` if none.
  static int lunarLeapMonthOfYear(int lunarYear) {
    try {
      return LunarYear.fromYear(lunarYear).getLeapMonth();
    } catch (_) {
      return 0;
    }
  }

  /// Returns the day count (`29` or `30`) for a lunar month.
  static int lunarDaysInMonth(
    int lunarYear,
    int lunarMonth, {
    bool leap = false,
  }) {
    try {
      final signed = leap ? -lunarMonth.abs() : lunarMonth.abs();
      return LunarYear.fromYear(lunarYear).getMonth(signed)?.getDayCount() ??
          29;
    } catch (_) {
      return 29;
    }
  }

  /// Converts a lunar calendar date to its corresponding local solar [DateTime].
  ///
  /// If [leap] is true for a year that does not have that leap month, it falls
  /// back to the regular month. Days exceeding the month length (e.g. 腊月三十
  /// in a 29-day year) are clamped to the last day of that month.
  static DateTime? lunarToSolar(
    int lunarYear,
    int lunarMonth,
    int lunarDay, {
    bool leap = false,
  }) {
    try {
      final ly = LunarYear.fromYear(lunarYear);
      final absMonth = lunarMonth.abs().clamp(1, 12);
      final useLeap = leap && ly.getLeapMonth() == absMonth;
      final signedMonth = useLeap ? -absMonth : absMonth;
      final lm = ly.getMonth(signedMonth);
      final maxDay = lm?.getDayCount() ?? 29;
      final clampedDay = lunarDay.clamp(1, maxDay);
      final solar = Lunar.fromYmd(lunarYear, signedMonth, clampedDay).getSolar();
      return DateTime(solar.getYear(), solar.getMonth(), solar.getDay());
    } catch (_) {
      return null;
    }
  }

  /// Converts a local solar [date] into lunar components and display label.
  static ({int year, int month, int day, bool leap, String label}) solarToLunar(
    DateTime date,
  ) {
    final lunar = Solar.fromYmd(date.year, date.month, date.day).getLunar();
    final rawMonth = lunar.getMonth();
    final month = rawMonth.abs();
    final leap = rawMonth < 0;
    final day = lunar.getDay();
    return (
      year: lunar.getYear(),
      month: month,
      day: day,
      leap: leap,
      label: '农历${lunar.getMonthInChinese()}月${lunar.getDayInChinese()}',
    );
  }

  /// Resolves an adaptive accent color for light/dark surfaces from [colorHue].
  static Color accentFromHue(
    double? hue,
    Brightness brightness,
    Color fallbackPrimary,
  ) {
    if (hue == null) return fallbackPrimary;
    final normalized = hue % 360.0;
    return HSLColor.fromAHSL(
      1.0,
      normalized < 0 ? normalized + 360.0 : normalized,
      0.68,
      brightness == Brightness.dark ? 0.72 : 0.42,
    ).toColor();
  }

  Color resolveAccentColor(Brightness brightness, Color fallbackPrimary) =>
      accentFromHue(colorHue, brightness, fallbackPrimary);

  Color resolveContainerColor(ColorScheme cs) {
    final accent = resolveAccentColor(cs.brightness, cs.primary);
    final alpha = cs.brightness == Brightness.dark ? 0.20 : 0.11;
    return Color.alphaBlend(
      accent.withValues(alpha: alpha),
      cs.surfaceContainerLowest,
    );
  }

  CountdownRepeatMode get effectiveRepeatMode =>
      repeatMode != CountdownRepeatMode.none
          ? repeatMode
          : (repeatYearly ? CountdownRepeatMode.yearly : CountdownRepeatMode.none);

  DateTime effectiveTargetDate(DateTime now) {
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final mode = effectiveRepeatMode;
    if (mode == CountdownRepeatMode.none) {
      return DateTime(targetDate.year, targetDate.month, targetDate.day);
    }
    if (mode == CountdownRepeatMode.monthly) {
      var year = targetDate.year;
      var month = targetDate.month;
      for (var i = 0; i < 1200; i++) {
        final day = targetDate.day.clamp(1, _daysInMonth(year, month));
        final candidate = DateTime(year, month, day);
        if (!candidate.isBefore(today)) return candidate;
        month++;
        if (month > 12) {
          month = 1;
          year++;
        }
      }
      return DateTime(targetDate.year, targetDate.month, targetDate.day);
    }
    if (mode == CountdownRepeatMode.everyNDays) {
      final step = (repeatIntervalDays ?? 0) < 1 ? 1 : repeatIntervalDays!;
      var candidate = DateTime(targetDate.year, targetDate.month, targetDate.day);
      if (candidate.isBefore(today)) {
        final diffDays = today.difference(candidate).inDays;
        final jumps = (diffDays + step - 1) ~/ step;
        candidate = DateTime(candidate.year, candidate.month, candidate.day + jumps * step);
      }
      return candidate;
    }
    if (isLunar) {
      for (final y in [
        today.year - 1,
        today.year,
        today.year + 1,
        today.year + 2,
      ]) {
        final solar = lunarToSolar(y, lunarMonth!, lunarDay!, leap: lunarLeap);
        if (solar != null && !solar.isBefore(today)) {
          return solar;
        }
      }
      return DateTime(targetDate.year, targetDate.month, targetDate.day);
    }
    final thisYearDay =
        targetDate.day.clamp(1, _daysInMonth(today.year, targetDate.month));
    final thisYear = DateTime(today.year, targetDate.month, thisYearDay);
    if (!thisYear.isBefore(today)) return thisYear;
    final nextYear = today.year + 1;
    final nextYearDay =
        targetDate.day.clamp(1, _daysInMonth(nextYear, targetDate.month));
    return DateTime(nextYear, targetDate.month, nextYearDay);
  }

  DateTime effectiveTargetDateTime(DateTime now) {
    final d = effectiveTargetDate(now);
    return DateTime(d.year, d.month, d.day, targetHour ?? 0, targetMinute ?? 0);
  }

  /// Positive = days remaining, 0 = today, negative = days elapsed.
  int daysDelta(DateTime now) {
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    return effectiveTargetDate(localNow).difference(today).inDays;
  }

  static DateTime _addYears(DateTime dt, int years) {
    final y = dt.year + years;
    final d = dt.day.clamp(1, _daysInMonth(y, dt.month));
    return DateTime(
      y,
      dt.month,
      d,
      dt.hour,
      dt.minute,
      dt.second,
      dt.millisecond,
      dt.microsecond,
    );
  }

  static DateTime _addMonths(DateTime dt, int months) {
    final totalMonths = dt.year * 12 + (dt.month - 1) + months;
    final y = totalMonths ~/ 12;
    final m = (totalMonths % 12) + 1;
    final d = dt.day.clamp(1, _daysInMonth(y, m));
    return DateTime(
      y,
      m,
      d,
      dt.hour,
      dt.minute,
      dt.second,
      dt.millisecond,
      dt.microsecond,
    );
  }

  static DateTime _addDays(DateTime dt, int days) {
    return DateTime(
      dt.year,
      dt.month,
      dt.day + days,
      dt.hour,
      dt.minute,
      dt.second,
      dt.millisecond,
      dt.microsecond,
    );
  }

  /// Splits `[from, to]` into whole calendar years, months, days, and elapsed
  /// hours, minutes, seconds.
  static TimeParts decompose(DateTime from, DateTime to) {
    if (!to.isAfter(from)) return TimeParts.zero;

    var cursor = from;

    var years = to.year - cursor.year;
    if (years > 0 && _addYears(cursor, years).isAfter(to)) {
      years--;
    }
    if (years < 0) years = 0;
    cursor = _addYears(cursor, years);

    var months = (to.year - cursor.year) * 12 + (to.month - cursor.month);
    if (months > 0 && _addMonths(cursor, months).isAfter(to)) {
      months--;
    }
    if (months < 0) months = 0;
    cursor = _addMonths(cursor, months);

    var days = DateTime(to.year, to.month, to.day)
        .difference(DateTime(cursor.year, cursor.month, cursor.day))
        .inDays;
    if (days > 0 && _addDays(cursor, days).isAfter(to)) {
      days--;
    }
    if (days < 0) days = 0;
    cursor = _addDays(cursor, days);

    final rem = to.difference(cursor);
    final totalSeconds = rem.inSeconds < 0 ? 0 : rem.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    return TimeParts(
      years: years,
      months: months,
      days: days,
      hours: hours,
      minutes: minutes,
      seconds: seconds,
    );
  }

  CountdownBreakdown breakdownAt(DateTime now) {
    final localNow = now.toLocal();
    final target = effectiveTargetDateTime(localNow);
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final targetDay = DateTime(target.year, target.month, target.day);
    final delta = targetDay.difference(today).inDays;

    if (target.isAfter(localNow)) {
      return CountdownBreakdown(
        phase: CountdownPhase.future,
        parts: decompose(localNow, target),
        effectiveTarget: target,
        daysDelta: delta,
      );
    }
    if (targetDay == today) {
      return CountdownBreakdown(
        phase: CountdownPhase.today,
        parts: decompose(target, localNow),
        effectiveTarget: target,
        daysDelta: 0,
      );
    }
    return CountdownBreakdown(
      phase: CountdownPhase.past,
      parts: decompose(target, localNow),
      effectiveTarget: target,
      daysDelta: delta,
    );
  }

  /// Formats elapsed/remaining time into 4 slots `[days, HH, mm, ss]`
  /// using total days rather than year/month calendar decomposition.
  List<String> formatDayTimeSlotsAt(DateTime now) {
    final localNow = now.toLocal();
    final target = effectiveTargetDateTime(localNow);
    final diff = target.isAfter(localNow)
        ? target.difference(localNow)
        : localNow.difference(target);
    final totalSeconds = diff.inSeconds < 0 ? 0 : diff.inSeconds;
    final days = totalSeconds ~/ 86400;
    final hours = (totalSeconds % 86400) ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    return [
      days.toString().padLeft(2, '0'),
      hours.toString().padLeft(2, '0'),
      minutes.toString().padLeft(2, '0'),
      seconds.toString().padLeft(2, '0'),
    ];
  }

  String get dateLabel =>
      '${targetDate.year.toString().padLeft(4, '0')}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}';

  String effectiveDateLabel(DateTime now) {
    final d = effectiveTargetDate(now);
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  String get timeLabel => hasTime
      ? '${targetHour!.toString().padLeft(2, '0')}:${targetMinute!.toString().padLeft(2, '0')}'
      : '';

  String? lunarDisplayLabel(DateTime now) {
    if (!isLunar) return null;
    try {
      return solarToLunar(effectiveTargetDate(now)).label;
    } catch (_) {
      return null;
    }
  }

  CountdownItem copyWith({
    String? id,
    String? title,
    DateTime? targetDate,
    int? targetHour,
    int? targetMinute,
    bool clearTime = false,
    int? lunarMonth,
    int? lunarDay,
    bool? lunarLeap,
    bool clearLunar = false,
    String? emoji,
    double? colorHue,
    bool clearColorHue = false,
    List<String>? tags,
    bool? repeatYearly,
    CountdownRepeatMode? repeatMode,
    int? repeatIntervalDays,
    bool clearRepeatIntervalDays = false,
    int? reminderDaysBefore,
    bool clearReminderDaysBefore = false,
    bool? isPinned,
    String? notes,
    DateTime? updatedAt,
    bool? isDeleted,
  }) =>
      CountdownItem(
        id: id ?? this.id,
        title: title ?? this.title,
        targetDate: targetDate ?? this.targetDate,
        targetHour: clearTime ? null : (targetHour ?? this.targetHour),
        targetMinute: clearTime ? null : (targetMinute ?? this.targetMinute),
        lunarMonth: clearLunar ? null : (lunarMonth ?? this.lunarMonth),
        lunarDay: clearLunar ? null : (lunarDay ?? this.lunarDay),
        lunarLeap: clearLunar ? false : (lunarLeap ?? this.lunarLeap),
        emoji: emoji ?? this.emoji,
        colorHue: clearColorHue ? null : (colorHue ?? this.colorHue),
        tags: tags ?? this.tags,
        repeatYearly: repeatYearly ?? this.repeatYearly,
        repeatMode: repeatMode ?? this.repeatMode,
        repeatIntervalDays: clearRepeatIntervalDays
            ? null
            : (repeatIntervalDays ?? this.repeatIntervalDays),
        reminderDaysBefore: clearReminderDaysBefore
            ? null
            : (reminderDaysBefore ?? this.reminderDaysBefore),
        isPinned: isPinned ?? this.isPinned,
        notes: notes ?? this.notes,
        updatedAt: updatedAt ?? this.updatedAt,
        isDeleted: isDeleted ?? this.isDeleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'targetDate': dateLabel,
        if (hasTime) 'targetHour': targetHour,
        if (hasTime) 'targetMinute': targetMinute,
        if (isLunar) 'lunarMonth': lunarMonth,
        if (isLunar) 'lunarDay': lunarDay,
        if (isLunar) 'lunarLeap': lunarLeap,
        'emoji': emoji,
        if (colorHue != null) 'colorHue': colorHue,
        if (tags.isNotEmpty) 'tags': tags,
        'repeatYearly': repeatYearly || repeatMode == CountdownRepeatMode.yearly,
        if (repeatMode != CountdownRepeatMode.none)
          'repeatMode': repeatMode.name,
        if (repeatIntervalDays != null && repeatIntervalDays! > 0)
          'repeatIntervalDays': repeatIntervalDays,
        if (reminderDaysBefore != null && reminderDaysBefore! >= 0)
          'reminderDaysBefore': reminderDaysBefore,
        'isPinned': isPinned,
        'notes': notes,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
        'isDeleted': isDeleted,
      };

  factory CountdownItem.fromJson(Map<String, dynamic> json) {
    DateTime target = DateTime.now();
    final rawDate = json['targetDate'] as String? ?? '';
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(rawDate);
    if (m != null) {
      target = DateTime(
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
      );
    } else {
      target = DateTime(target.year, target.month, target.day);
    }

    double? parsedHue = (json['colorHue'] as num?)?.toDouble();
    if (parsedHue == null) {
      final legacyColor = (json['colorValue'] as num?)?.toInt();
      if (legacyColor != null && legacyColor != 0xFF4772FA) {
        parsedHue = HSLColor.fromColor(Color(legacyColor)).hue;
      }
    }

    final rawHour = (json['targetHour'] as num?)?.toInt();
    final rawMinute = (json['targetMinute'] as num?)?.toInt();
    final validTime = rawHour != null &&
        rawMinute != null &&
        rawHour >= 0 &&
        rawHour <= 23 &&
        rawMinute >= 0 &&
        rawMinute <= 59;

    final rawLunarMonth = (json['lunarMonth'] as num?)?.toInt();
    final rawLunarDay = (json['lunarDay'] as num?)?.toInt();
    final validLunar = rawLunarMonth != null &&
        rawLunarDay != null &&
        rawLunarMonth >= 1 &&
        rawLunarMonth <= 12 &&
        rawLunarDay >= 1 &&
        rawLunarDay <= 30;

    final parsedTags = <String>[];
    if (json['tags'] is List) {
      for (final t in json['tags'] as List) {
        final s = t.toString().trim();
        if (s.isNotEmpty && !parsedTags.contains(s)) {
          parsedTags.add(s);
        }
      }
    }

    return CountdownItem(
      id: (json['id'] as String? ?? '').trim(),
      title: (json['title'] as String? ?? '').trim(),
      targetDate: target,
      targetHour: validTime ? rawHour : null,
      targetMinute: validTime ? rawMinute : null,
      lunarMonth: validLunar ? rawLunarMonth : null,
      lunarDay: validLunar ? rawLunarDay : null,
      lunarLeap: validLunar && json['lunarLeap'] == true,
      emoji: (json['emoji'] as String? ?? '📅').trim().isEmpty
          ? '📅'
          : (json['emoji'] as String).trim(),
      colorHue: parsedHue,
      tags: parsedTags,
      repeatYearly: json['repeatYearly'] == true,
      repeatMode: () {
        final raw = json['repeatMode'] as String?;
        for (final m in CountdownRepeatMode.values) {
          if (m.name == raw) return m;
        }
        return json['repeatYearly'] == true
            ? CountdownRepeatMode.yearly
            : CountdownRepeatMode.none;
      }(),
      repeatIntervalDays: (json['repeatIntervalDays'] as num?)?.toInt(),
      reminderDaysBefore: (json['reminderDaysBefore'] as num?)?.toInt(),
      isPinned: json['isPinned'] == true,
      notes: (json['notes'] as String? ?? '').trim(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      isDeleted: json['isDeleted'] == true,
    );
  }
}
