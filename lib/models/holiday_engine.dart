import 'package:lunar/lunar.dart';

import '../language.dart';
import 'countdown_item.dart';

enum HolidayCategory {
  publicHoliday,
  commonFestival,
}

extension HolidayCategoryExt on HolidayCategory {
  String get label => switch (this) {
        HolidayCategory.publicHoliday => tr('法定节假日', 'Public holidays'),
        HolidayCategory.commonFestival => tr('常见节日', 'Common festivals'),
      };
}

class BuiltInFestivalSpec {
  final String id;
  final String titleZh;
  final String titleEn;
  final String emoji;
  final double colorHue;
  final HolidayCategory category;
  final String tag;

  // Date rules (exactly one rule is populated)
  final int? solarMonth;
  final int? solarDay;
  final int? lunarMonth;
  final int? lunarDay;
  final int? nthWeekdayMonth;
  final int? nthWeekday; // DateTime.monday..DateTime.sunday
  final int? nthWeekdayIndex; // 1-based (e.g. 2 = 2nd Sunday)
  final String? jieQiName;

  const BuiltInFestivalSpec({
    required this.id,
    required this.titleZh,
    required this.titleEn,
    required this.emoji,
    required this.colorHue,
    required this.category,
    required this.tag,
    this.solarMonth,
    this.solarDay,
    this.lunarMonth,
    this.lunarDay,
    this.nthWeekdayMonth,
    this.nthWeekday,
    this.nthWeekdayIndex,
    this.jieQiName,
  });

  String get title => tr(titleZh, titleEn);
  bool get isLunarRule => lunarMonth != null && lunarDay != null;
  bool get isPublicHoliday => category == HolidayCategory.publicHoliday;
}

class HolidayOverride {
  final bool isPinned;
  final String notes;

  const HolidayOverride({
    this.isPinned = false,
    this.notes = '',
  });

  bool get isEmpty => !isPinned && notes.trim().isEmpty;

  HolidayOverride copyWith({
    bool? isPinned,
    String? notes,
  }) =>
      HolidayOverride(
        isPinned: isPinned ?? this.isPinned,
        notes: notes ?? this.notes,
      );

  Map<String, dynamic> toJson() => {
        if (isPinned) 'isPinned': true,
        if (notes.trim().isNotEmpty) 'notes': notes.trim(),
      };

  factory HolidayOverride.fromJson(Map<String, dynamic> json) =>
      HolidayOverride(
        isPinned: json['isPinned'] == true,
        notes: (json['notes'] as String? ?? '').trim(),
      );
}

class HolidayPreferences {
  final bool showPublicHolidays;
  final bool showCommonFestivals;
  final bool showCalendarDecorations;
  final Set<String> disabledIds;
  final bool notifyHolidays;
  final List<int> publicHolidayLeadDays;
  final List<int> commonFestivalLeadDays;
  final int notifyHour;
  final int notifyMinute;
  final bool compactHolidayList;
  final bool preferPersonalForHeroAndWidget;
  final Map<String, HolidayOverride> overrides;
  final DateTime updatedAt;

  const HolidayPreferences({
    this.showPublicHolidays = false,
    this.showCommonFestivals = false,
    this.showCalendarDecorations = true,
    this.disabledIds = const <String>{},
    this.notifyHolidays = true,
    this.publicHolidayLeadDays = const [7],
    this.commonFestivalLeadDays = const [3],
    this.notifyHour = 9,
    this.notifyMinute = 0,
    this.compactHolidayList = true,
    this.preferPersonalForHeroAndWidget = true,
    this.overrides = const <String, HolidayOverride>{},
    required this.updatedAt,
  });

  static final DateTime epoch =
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  factory HolidayPreferences.defaults() => HolidayPreferences(updatedAt: epoch);

  bool get isDefaultUntouched => updatedAt.millisecondsSinceEpoch == 0;

  bool get hasAnyFestivalCategoryEnabled =>
      showPublicHolidays || showCommonFestivals;

  bool isCategoryEnabled(HolidayCategory category) => switch (category) {
        HolidayCategory.publicHoliday => showPublicHolidays,
        HolidayCategory.commonFestival => showCommonFestivals,
      };

  bool isSpecEnabled(BuiltInFestivalSpec spec) =>
      isCategoryEnabled(spec.category) && !disabledIds.contains(spec.id);

  String get notifyTimeLabel =>
      '${notifyHour.toString().padLeft(2, '0')}:${notifyMinute.toString().padLeft(2, '0')}';

  HolidayPreferences copyWith({
    bool? showPublicHolidays,
    bool? showCommonFestivals,
    bool? showCalendarDecorations,
    Set<String>? disabledIds,
    bool? notifyHolidays,
    List<int>? publicHolidayLeadDays,
    List<int>? commonFestivalLeadDays,
    int? notifyHour,
    int? notifyMinute,
    bool? compactHolidayList,
    bool? preferPersonalForHeroAndWidget,
    Map<String, HolidayOverride>? overrides,
    DateTime? updatedAt,
  }) =>
      HolidayPreferences(
        showPublicHolidays: showPublicHolidays ?? this.showPublicHolidays,
        showCommonFestivals: showCommonFestivals ?? this.showCommonFestivals,
        showCalendarDecorations:
            showCalendarDecorations ?? this.showCalendarDecorations,
        disabledIds: disabledIds ?? this.disabledIds,
        notifyHolidays: notifyHolidays ?? this.notifyHolidays,
        publicHolidayLeadDays:
            publicHolidayLeadDays ?? this.publicHolidayLeadDays,
        commonFestivalLeadDays:
            commonFestivalLeadDays ?? this.commonFestivalLeadDays,
        notifyHour: notifyHour ?? this.notifyHour,
        notifyMinute: notifyMinute ?? this.notifyMinute,
        compactHolidayList: compactHolidayList ?? this.compactHolidayList,
        preferPersonalForHeroAndWidget: preferPersonalForHeroAndWidget ??
            this.preferPersonalForHeroAndWidget,
        overrides: overrides ?? this.overrides,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() {
    final sortedDisabled = disabledIds.toList()..sort();
    final sortedPublicLeads = [...publicHolidayLeadDays]
      ..sort((a, b) => b.compareTo(a));
    final sortedCommonLeads = [...commonFestivalLeadDays]
      ..sort((a, b) => b.compareTo(a));
    final sortedOverrideKeys = overrides.keys.toList()..sort();
    return {
      'showPublicHolidays': showPublicHolidays,
      'showCommonFestivals': showCommonFestivals,
      'showCalendarDecorations': showCalendarDecorations,
      'disabledIds': sortedDisabled,
      'notifyHolidays': notifyHolidays,
      'publicHolidayLeadDays': sortedPublicLeads,
      'commonFestivalLeadDays': sortedCommonLeads,
      'notifyHour': notifyHour,
      'notifyMinute': notifyMinute,
      'compactHolidayList': compactHolidayList,
      'preferPersonalForHeroAndWidget': preferPersonalForHeroAndWidget,
      'overrides': {
        for (final k in sortedOverrideKeys)
          if (!overrides[k]!.isEmpty) k: overrides[k]!.toJson(),
      },
      'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
    };
  }

  static List<int> _parseLeadDays(dynamic raw, List<int> fallback) {
    if (raw is! List) return fallback;
    final out = <int>{};
    for (final item in raw) {
      if (item is num) {
        final v = item.toInt();
        if (v >= 0 && v <= 90) out.add(v);
      }
    }
    return out.toList()..sort((a, b) => b.compareTo(a));
  }

  factory HolidayPreferences.fromJson(Map<String, dynamic> json) {
    final rawDisabled = json['disabledIds'];
    final disabled = <String>{};
    if (rawDisabled is List) {
      for (final id in rawDisabled) {
        final s = id.toString().trim();
        if (s.isNotEmpty) disabled.add(s);
      }
    }
    final parsedOverrides = <String, HolidayOverride>{};
    if (json['overrides'] is Map) {
      final rawMap = Map<String, dynamic>.from(json['overrides'] as Map);
      for (final entry in rawMap.entries) {
        if (entry.value is Map) {
          final ov = HolidayOverride.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
          if (!ov.isEmpty) {
            parsedOverrides[entry.key] = ov;
          }
        }
      }
    }
    final hour = ((json['notifyHour'] as num?)?.toInt() ?? 9).clamp(0, 23);
    final minute = ((json['notifyMinute'] as num?)?.toInt() ?? 0).clamp(0, 59);
    return HolidayPreferences(
      showPublicHolidays: json['showPublicHolidays'] == true,
      showCommonFestivals: json['showCommonFestivals'] == true,
      showCalendarDecorations: json['showCalendarDecorations'] != false,
      disabledIds: disabled,
      notifyHolidays: json['notifyHolidays'] != false,
      publicHolidayLeadDays:
          _parseLeadDays(json['publicHolidayLeadDays'], const [7]),
      commonFestivalLeadDays:
          _parseLeadDays(json['commonFestivalLeadDays'], const [3]),
      notifyHour: hour,
      notifyMinute: minute,
      compactHolidayList: json['compactHolidayList'] != false,
      preferPersonalForHeroAndWidget:
          json['preferPersonalForHeroAndWidget'] != false,
      overrides: parsedOverrides,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
    );
  }

  static HolidayPreferences merge(
    HolidayPreferences local,
    HolidayPreferences remote,
  ) {
    if (remote.updatedAt.isAfter(local.updatedAt)) return remote;
    return local;
  }
}

class HolidayNotificationEvent {
  final String key;
  final String title;
  final String body;
  final DateTime scheduledAt;

  const HolidayNotificationEvent({
    required this.key,
    required this.title,
    required this.body,
    required this.scheduledAt,
  });
}

class TodayHolidayBannerInfo {
  final String key;
  final String emoji;
  final String title;
  final String subtitle;

  const TodayHolidayBannerInfo({
    required this.key,
    required this.emoji,
    required this.title,
    required this.subtitle,
  });
}

class CalendarDayDecoration {
  final String subLabel;
  final bool isHighlight;
  final List<CountdownItem> dayCountdowns;

  const CalendarDayDecoration({
    required this.subLabel,
    required this.isHighlight,
    this.dayCountdowns = const [],
  });
}

class HolidayEngine {
  HolidayEngine._();

  static const List<BuiltInFestivalSpec> specs = [
    // 法定节假日 (8) — legacy IDs preserved
    BuiltInFestivalSpec(
      id: 'builtin_holiday_new_year',
      titleZh: '元旦',
      titleEn: 'New Year\'s Day',
      emoji: '🎉',
      colorHue: 225.0,
      category: HolidayCategory.publicHoliday,
      tag: '假期',
      solarMonth: 1,
      solarDay: 1,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_holiday_eve',
      titleZh: '除夕',
      titleEn: 'Lunar New Year\'s Eve',
      emoji: '🧨',
      colorHue: 0.0,
      category: HolidayCategory.publicHoliday,
      tag: '假期',
      lunarMonth: 12,
      lunarDay: 30,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_holiday_spring',
      titleZh: '春节',
      titleEn: 'Spring Festival',
      emoji: '🧧',
      colorHue: 4.0,
      category: HolidayCategory.publicHoliday,
      tag: '假期',
      lunarMonth: 1,
      lunarDay: 1,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_holiday_qingming',
      titleZh: '清明节',
      titleEn: 'Qingming Festival',
      emoji: '🌿',
      colorHue: 140.0,
      category: HolidayCategory.publicHoliday,
      tag: '假期',
      jieQiName: '清明',
    ),
    BuiltInFestivalSpec(
      id: 'builtin_holiday_labor',
      titleZh: '劳动节',
      titleEn: 'Labor Day',
      emoji: '🌿',
      colorHue: 152.0,
      category: HolidayCategory.publicHoliday,
      tag: '假期',
      solarMonth: 5,
      solarDay: 1,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_holiday_dragon_boat',
      titleZh: '端午节',
      titleEn: 'Dragon Boat Festival',
      emoji: '🐉',
      colorHue: 162.0,
      category: HolidayCategory.publicHoliday,
      tag: '假期',
      lunarMonth: 5,
      lunarDay: 5,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_holiday_mid_autumn',
      titleZh: '中秋节',
      titleEn: 'Mid-Autumn Festival',
      emoji: '🥮',
      colorHue: 36.0,
      category: HolidayCategory.publicHoliday,
      tag: '假期',
      lunarMonth: 8,
      lunarDay: 15,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_holiday_national',
      titleZh: '国庆节',
      titleEn: 'National Day',
      emoji: '🇨🇳',
      colorHue: 4.0,
      category: HolidayCategory.publicHoliday,
      tag: '假期',
      solarMonth: 10,
      solarDay: 1,
    ),
    // 常见节日 (14) — legacy IDs preserved
    BuiltInFestivalSpec(
      id: 'builtin_festival_laba',
      titleZh: '腊八节',
      titleEn: 'Laba Festival',
      emoji: '🥣',
      colorHue: 32.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      lunarMonth: 12,
      lunarDay: 8,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_xiaonian',
      titleZh: '小年',
      titleEn: 'Little New Year',
      emoji: '🏮',
      colorHue: 14.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      lunarMonth: 12,
      lunarDay: 23,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_lantern',
      titleZh: '元宵节',
      titleEn: 'Lantern Festival',
      emoji: '🏮',
      colorHue: 24.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      lunarMonth: 1,
      lunarDay: 15,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_longtaitou',
      titleZh: '龙抬头',
      titleEn: 'Longtaitou',
      emoji: '🐲',
      colorHue: 158.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      lunarMonth: 2,
      lunarDay: 2,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_qixi',
      titleZh: '七夕',
      titleEn: 'Qixi Festival',
      emoji: '💕',
      colorHue: 340.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      lunarMonth: 7,
      lunarDay: 7,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_double_ninth',
      titleZh: '重阳节',
      titleEn: 'Double Ninth Festival',
      emoji: '🌼',
      colorHue: 42.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      lunarMonth: 9,
      lunarDay: 9,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_dongzhi',
      titleZh: '冬至',
      titleEn: 'Winter Solstice',
      emoji: '🥟',
      colorHue: 210.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      jieQiName: '冬至',
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_valentine',
      titleZh: '情人节',
      titleEn: 'Valentine\'s Day',
      emoji: '❤️',
      colorHue: 348.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      solarMonth: 2,
      solarDay: 14,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_womens',
      titleZh: '妇女节',
      titleEn: 'Women\'s Day',
      emoji: '🌷',
      colorHue: 325.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      solarMonth: 3,
      solarDay: 8,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_mothers',
      titleZh: '母亲节',
      titleEn: 'Mother\'s Day',
      emoji: '💐',
      colorHue: 336.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      nthWeekdayMonth: 5,
      nthWeekday: DateTime.sunday,
      nthWeekdayIndex: 2,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_children',
      titleZh: '儿童节',
      titleEn: 'Children\'s Day',
      emoji: '🎈',
      colorHue: 196.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      solarMonth: 6,
      solarDay: 1,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_fathers',
      titleZh: '父亲节',
      titleEn: 'Father\'s Day',
      emoji: '👔',
      colorHue: 218.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      nthWeekdayMonth: 6,
      nthWeekday: DateTime.sunday,
      nthWeekdayIndex: 3,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_teachers',
      titleZh: '教师节',
      titleEn: 'Teachers\' Day',
      emoji: '🍎',
      colorHue: 22.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      solarMonth: 9,
      solarDay: 10,
    ),
    BuiltInFestivalSpec(
      id: 'builtin_festival_christmas',
      titleZh: '圣诞节',
      titleEn: 'Christmas',
      emoji: '🎄',
      colorHue: 152.0,
      category: HolidayCategory.commonFestival,
      tag: '节日',
      solarMonth: 12,
      solarDay: 25,
    ),
  ];

  static final Map<String, BuiltInFestivalSpec> _specById = {
    for (final s in specs) s.id: s,
  };

  static BuiltInFestivalSpec? specById(String id) => _specById[id];

  static bool isPublicHolidayId(String id) =>
      _specById[id]?.isPublicHoliday == true;

  static List<BuiltInFestivalSpec> specsForCategory(HolidayCategory category) =>
      specs.where((s) => s.category == category).toList(growable: false);

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _fmtDateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _shortWeekday(DateTime d) {
    final names = [
      tr('周一', 'Mon'),
      tr('周二', 'Tue'),
      tr('周三', 'Wed'),
      tr('周四', 'Thu'),
      tr('周五', 'Fri'),
      tr('周六', 'Sat'),
      tr('周日', 'Sun'),
    ];
    return names[d.weekday - 1];
  }

  static DateTime _nthWeekdayOfMonth(int year, int month, int weekday, int nth) {
    final first = DateTime(year, month, 1);
    final offset = (weekday - first.weekday + 7) % 7;
    return DateTime(year, month, 1 + offset + (nth - 1) * 7);
  }

  static DateTime? _jieQiDate(int year, String jieQiName) {
    try {
      final probeMonth = jieQiName == '冬至' ? 12 : 4;
      final table = Solar.fromYmd(year, probeMonth, 1).getLunar().getJieQiTable();
      final s = table[jieQiName];
      if (s != null && s.getYear() == year) {
        return DateTime(s.getYear(), s.getMonth(), s.getDay());
      }
      final alt =
          Solar.fromYmd(year, 6, 15).getLunar().getJieQiTable()[jieQiName];
      if (alt != null && alt.getYear() == year) {
        return DateTime(alt.getYear(), alt.getMonth(), alt.getDay());
      }
    } catch (_) {}
    return null;
  }

  static DateTime? _dateForSpecInYear(BuiltInFestivalSpec spec, int year) {
    if (spec.solarMonth != null && spec.solarDay != null) {
      return DateTime(year, spec.solarMonth!, spec.solarDay!);
    }
    if (spec.lunarMonth != null && spec.lunarDay != null) {
      return CountdownItem.lunarToSolar(year, spec.lunarMonth!, spec.lunarDay!);
    }
    if (spec.nthWeekdayMonth != null &&
        spec.nthWeekday != null &&
        spec.nthWeekdayIndex != null) {
      return _nthWeekdayOfMonth(
        year,
        spec.nthWeekdayMonth!,
        spec.nthWeekday!,
        spec.nthWeekdayIndex!,
      );
    }
    if (spec.jieQiName != null) {
      return _jieQiDate(year, spec.jieQiName!) ??
          DateTime(
            year,
            spec.jieQiName == '冬至' ? 12 : 4,
            spec.jieQiName == '冬至' ? 22 : 5,
          );
    }
    return null;
  }

  static DateTime resolveSpecDate(BuiltInFestivalSpec spec, DateTime now) {
    final today = _dateOnly(now.toLocal());
    final years = spec.isLunarRule
        ? [today.year - 1, today.year, today.year + 1, today.year + 2]
        : [today.year, today.year + 1, today.year + 2];
    for (final y in years) {
      final d = _dateForSpecInYear(spec, y);
      if (d != null && !d.isBefore(today)) return d;
    }
    return today;
  }

  static List<CountdownItem> buildEnabledCountdownItems(
    DateTime now,
    HolidayPreferences prefs,
  ) {
    final stamp = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final items = <CountdownItem>[];
    for (final spec in specs) {
      if (!prefs.isSpecEnabled(spec)) continue;
      final ov = prefs.overrides[spec.id];
      items.add(
        CountdownItem(
          id: spec.id,
          title: spec.title,
          targetDate: resolveSpecDate(spec, now),
          lunarMonth: spec.lunarMonth,
          lunarDay: spec.lunarDay,
          emoji: spec.emoji,
          colorHue: spec.colorHue,
          tags: [spec.tag],
          repeatYearly: spec.jieQiName == null && spec.nthWeekdayMonth == null,
          isPinned: ov?.isPinned ?? false,
          notes: ov?.notes ?? '',
          updatedAt: stamp,
        ),
      );
    }
    return items;
  }

  /// Generates active holiday & festival notifications within `[now, now + daysAhead]`.
  static List<HolidayNotificationEvent> buildUpcomingNotifications(
    DateTime now,
    HolidayPreferences prefs, {
    int daysAhead = 45,
  }) {
    if (!prefs.notifyHolidays || !prefs.hasAnyFestivalCategoryEnabled) {
      return const [];
    }
    final localNow = now.toLocal();
    final today = _dateOnly(localNow);
    final endDay = today.add(Duration(days: daysAhead));
    final events = <HolidayNotificationEvent>[];
    final seenKeys = <String>{};

    for (final spec in specs) {
      if (!prefs.isSpecEnabled(spec)) continue;
      final leads = spec.isPublicHoliday
          ? prefs.publicHolidayLeadDays
          : prefs.commonFestivalLeadDays;
      if (leads.isEmpty) continue;
      final occ = resolveSpecDate(spec, today);
      if (occ.isAfter(endDay.add(const Duration(days: 15)))) continue;

      for (final lead in leads) {
        final remindDay = occ.subtract(Duration(days: lead));
        final when = DateTime(
          remindDay.year,
          remindDay.month,
          remindDay.day,
          prefs.notifyHour,
          prefs.notifyMinute,
        );
        if (!when.isAfter(localNow) || when.isAfter(endDay)) continue;
        final key = 'festival_${spec.id}_${_fmtDateKey(occ)}_lead$lead';
        if (!seenKeys.add(key)) continue;
        final title = lead == 0
            ? (spec.isPublicHoliday
                ? tr(
                    '${spec.emoji} 今天是${spec.title} · 享受假期吧',
                    '${spec.emoji} ${spec.title} · Enjoy your holiday',
                  )
                : tr(
                    '${spec.emoji} 今天是${spec.title}',
                    '${spec.emoji} Today is ${spec.title}',
                  ))
            : tr(
                '${spec.emoji} 还有 $lead 天是${spec.title}',
                '${spec.emoji} ${spec.title} in $lead day${lead > 1 ? 's' : ''}',
              );
        final body = lead == 0 && spec.isPublicHoliday
            ? tr(
                '${occ.month}月${occ.day}日（${_shortWeekday(occ)}）· 享受假期吧！',
                '${occ.month}/${occ.day} (${_shortWeekday(occ)}) · Enjoy your holiday!',
              )
            : tr(
                '${occ.month}月${occ.day}日（${_shortWeekday(occ)}）',
                '${occ.month}/${occ.day} (${_shortWeekday(occ)})',
              );
        events.add(HolidayNotificationEvent(
          key: key,
          title: title,
          body: body,
          scheduledAt: when,
        ));
      }
    }

    events.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return events;
  }

  /// Lightweight Today banner:
  /// 1) Today is an enabled public holiday ("享受假期吧")
  /// 2) Today is an enabled common festival
  /// 3) Next enabled public holiday is within 1–3 days
  static TodayHolidayBannerInfo? todayBanner(
    DateTime now,
    HolidayPreferences prefs,
  ) {
    if (!prefs.hasAnyFestivalCategoryEnabled) return null;
    final today = _dateOnly(now.toLocal());

    for (final spec in specs) {
      if (!prefs.isSpecEnabled(spec)) continue;
      final d = _dateForSpecInYear(spec, today.year);
      if (d == today) {
        return TodayHolidayBannerInfo(
          key: 'banner_today_${spec.id}_${_fmtDateKey(today)}',
          emoji: spec.emoji,
          title: spec.isPublicHoliday
              ? tr(
                  '今天是${spec.title} · 享受假期吧',
                  '${spec.title} · Enjoy your holiday',
                )
              : tr('今天是${spec.title}', 'Today is ${spec.title}'),
          subtitle: tr('点此查看倒数纪念日', 'Tap to open Countdowns'),
        );
      }
    }

    if (prefs.showPublicHolidays) {
      for (final spec in specs) {
        if (!spec.isPublicHoliday || !prefs.isSpecEnabled(spec)) continue;
        final occ = resolveSpecDate(spec, today);
        final diff = occ.difference(today).inDays;
        if (diff >= 1 && diff <= 3) {
          return TodayHolidayBannerInfo(
            key: 'banner_soon_${spec.id}_${_fmtDateKey(today)}',
            emoji: spec.emoji,
            title: tr(
              '还有 $diff 天是${spec.title}',
              '${spec.title} in $diff day${diff > 1 ? 's' : ''}',
            ),
            subtitle: tr(
              '${occ.month}月${occ.day}日（${_shortWeekday(occ)}）',
              '${occ.month}/${occ.day} (${_shortWeekday(occ)})',
            ),
          );
        }
      }
    }

    return null;
  }

  /// Checks whether a personal countdown falls on [date].
  static bool _countdownMatchesDate(CountdownItem c, DateTime date) {
    if (c.isDeleted || c.isBuiltIn) return false;
    final d = _dateOnly(date);
    if (!c.repeatYearly) {
      return _dateOnly(c.targetDate) == d;
    }
    if (c.isLunar) {
      final info = CountdownItem.solarToLunar(d);
      return info.month == c.lunarMonth && info.day == c.lunarDay;
    }
    return c.targetDate.month == d.month && c.targetDate.day == d.day;
  }

  /// Builds calendar overlay text (personal countdowns, enabled festivals,
  /// 24 solar terms, and lunar day label).
  static CalendarDayDecoration calendarDecoration(
    DateTime date,
    HolidayPreferences prefs,
    List<CountdownItem> personalCountdowns,
  ) {
    final d = _dateOnly(date);
    final matchedCountdowns = personalCountdowns
        .where((c) => _countdownMatchesDate(c, d))
        .toList();

    if (matchedCountdowns.isNotEmpty) {
      return CalendarDayDecoration(
        subLabel: matchedCountdowns.first.title,
        isHighlight: true,
        dayCountdowns: matchedCountdowns,
      );
    }

    for (final spec in specs) {
      if (!prefs.isSpecEnabled(spec)) continue;
      if (_dateForSpecInYear(spec, d.year) == d) {
        return CalendarDayDecoration(
          subLabel: spec.title,
          isHighlight: true,
        );
      }
    }

    try {
      final lunar = Solar.fromYmd(d.year, d.month, d.day).getLunar();
      final jq = lunar.getJieQi();
      if (jq.isNotEmpty) {
        return CalendarDayDecoration(
          subLabel: jq,
          isHighlight: true,
        );
      }
      final dayLabel = lunar.getDay() == 1
          ? '${lunar.getMonthInChinese()}月'
          : lunar.getDayInChinese();
      return CalendarDayDecoration(
        subLabel: dayLabel,
        isHighlight: false,
      );
    } catch (_) {
      return const CalendarDayDecoration(
        subLabel: '',
        isHighlight: false,
      );
    }
  }
}
