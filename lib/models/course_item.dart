import 'dart:convert';

class CourseSectionTime {
  final int section;
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;

  const CourseSectionTime({
    required this.section,
    required this.startHour,
    required this.startMinute,
    required this.endHour,
    required this.endMinute,
  });

  String get startLabel =>
      '${startHour.toString().padLeft(2, '0')}:${startMinute.toString().padLeft(2, '0')}';

  String get endLabel =>
      '${endHour.toString().padLeft(2, '0')}:${endMinute.toString().padLeft(2, '0')}';

  String get rangeLabel => '$startLabel-$endLabel';

  CourseSectionTime copyWith({
    int? section,
    int? startHour,
    int? startMinute,
    int? endHour,
    int? endMinute,
  }) =>
      CourseSectionTime(
        section: section ?? this.section,
        startHour: startHour ?? this.startHour,
        startMinute: startMinute ?? this.startMinute,
        endHour: endHour ?? this.endHour,
        endMinute: endMinute ?? this.endMinute,
      );

  Map<String, dynamic> toJson() => {
        'section': section,
        'startHour': startHour,
        'startMinute': startMinute,
        'endHour': endHour,
        'endMinute': endMinute,
      };

  factory CourseSectionTime.fromJson(Map<String, dynamic> json) =>
      CourseSectionTime(
        section: (json['section'] as num?)?.toInt() ?? 1,
        startHour: (json['startHour'] as num?)?.toInt() ?? 8,
        startMinute: (json['startMinute'] as num?)?.toInt() ?? 30,
        endHour: (json['endHour'] as num?)?.toInt() ?? 9,
        endMinute: (json['endMinute'] as num?)?.toInt() ?? 20,
      );

  /// Default UCAS 12-section schedule (customizable by user).
  static const List<CourseSectionTime> defaultSections = [
    CourseSectionTime(section: 1, startHour: 8, startMinute: 30, endHour: 9, endMinute: 20),
    CourseSectionTime(section: 2, startHour: 9, startMinute: 20, endHour: 10, endMinute: 10),
    CourseSectionTime(section: 3, startHour: 10, startMinute: 30, endHour: 11, endMinute: 20),
    CourseSectionTime(section: 4, startHour: 11, startMinute: 20, endHour: 12, endMinute: 10),
    CourseSectionTime(section: 5, startHour: 13, startMinute: 30, endHour: 14, endMinute: 20),
    CourseSectionTime(section: 6, startHour: 14, startMinute: 20, endHour: 15, endMinute: 10),
    CourseSectionTime(section: 7, startHour: 15, startMinute: 30, endHour: 16, endMinute: 20),
    CourseSectionTime(section: 8, startHour: 16, startMinute: 20, endHour: 17, endMinute: 10),
    CourseSectionTime(section: 9, startHour: 17, startMinute: 20, endHour: 18, endMinute: 10),
    CourseSectionTime(section: 10, startHour: 19, startMinute: 0, endHour: 19, endMinute: 50),
    CourseSectionTime(section: 11, startHour: 19, startMinute: 50, endHour: 20, endMinute: 40),
    CourseSectionTime(section: 12, startHour: 20, startMinute: 50, endHour: 21, endMinute: 40),
  ];
}

class CourseSchedulePreset {
  final String id;
  final String name;
  final String description;
  final List<CourseSectionTime> sections;

  const CourseSchedulePreset({
    required this.id,
    required this.name,
    required this.description,
    required this.sections,
  });

  static const List<CourseSchedulePreset> presets = [
    CourseSchedulePreset(
      id: 'ucas_830',
      name: '国科大作息',
      description: '8:30 起 · 50 分钟',
      sections: CourseSectionTime.defaultSections,
    ),
    CourseSchedulePreset(
      id: 'std_800_45',
      name: '通用 8:00 作息',
      description: '8:00 起 · 45 分钟',
      sections: [
        CourseSectionTime(section: 1, startHour: 8, startMinute: 0, endHour: 8, endMinute: 45),
        CourseSectionTime(section: 2, startHour: 8, startMinute: 55, endHour: 9, endMinute: 40),
        CourseSectionTime(section: 3, startHour: 10, startMinute: 0, endHour: 10, endMinute: 45),
        CourseSectionTime(section: 4, startHour: 10, startMinute: 55, endHour: 11, endMinute: 40),
        CourseSectionTime(section: 5, startHour: 14, startMinute: 0, endHour: 14, endMinute: 45),
        CourseSectionTime(section: 6, startHour: 14, startMinute: 55, endHour: 15, endMinute: 40),
        CourseSectionTime(section: 7, startHour: 16, startMinute: 0, endHour: 16, endMinute: 45),
        CourseSectionTime(section: 8, startHour: 16, startMinute: 55, endHour: 17, endMinute: 40),
        CourseSectionTime(section: 9, startHour: 19, startMinute: 0, endHour: 19, endMinute: 45),
        CourseSectionTime(section: 10, startHour: 19, startMinute: 55, endHour: 20, endMinute: 40),
        CourseSectionTime(section: 11, startHour: 20, startMinute: 50, endHour: 21, endMinute: 35),
        CourseSectionTime(section: 12, startHour: 21, startMinute: 45, endHour: 22, endMinute: 30),
      ],
    ),
    CourseSchedulePreset(
      id: 'std_820_45',
      name: '8:20 作息',
      description: '8:20 起 · 45 分钟',
      sections: [
        CourseSectionTime(section: 1, startHour: 8, startMinute: 20, endHour: 9, endMinute: 5),
        CourseSectionTime(section: 2, startHour: 9, startMinute: 15, endHour: 10, endMinute: 0),
        CourseSectionTime(section: 3, startHour: 10, startMinute: 20, endHour: 11, endMinute: 5),
        CourseSectionTime(section: 4, startHour: 11, startMinute: 15, endHour: 12, endMinute: 0),
        CourseSectionTime(section: 5, startHour: 14, startMinute: 0, endHour: 14, endMinute: 45),
        CourseSectionTime(section: 6, startHour: 14, startMinute: 55, endHour: 15, endMinute: 40),
        CourseSectionTime(section: 7, startHour: 16, startMinute: 0, endHour: 16, endMinute: 45),
        CourseSectionTime(section: 8, startHour: 16, startMinute: 55, endHour: 17, endMinute: 40),
        CourseSectionTime(section: 9, startHour: 19, startMinute: 0, endHour: 19, endMinute: 45),
        CourseSectionTime(section: 10, startHour: 19, startMinute: 55, endHour: 20, endMinute: 40),
        CourseSectionTime(section: 11, startHour: 20, startMinute: 50, endHour: 21, endMinute: 35),
        CourseSectionTime(section: 12, startHour: 21, startMinute: 45, endHour: 22, endMinute: 30),
      ],
    ),
    CourseSchedulePreset(
      id: 'std_800_50',
      name: '8:00 连堂作息',
      description: '8:00 起 · 50 分钟',
      sections: [
        CourseSectionTime(section: 1, startHour: 8, startMinute: 0, endHour: 8, endMinute: 50),
        CourseSectionTime(section: 2, startHour: 9, startMinute: 0, endHour: 9, endMinute: 50),
        CourseSectionTime(section: 3, startHour: 10, startMinute: 10, endHour: 11, endMinute: 0),
        CourseSectionTime(section: 4, startHour: 11, startMinute: 10, endHour: 12, endMinute: 0),
        CourseSectionTime(section: 5, startHour: 13, startMinute: 30, endHour: 14, endMinute: 20),
        CourseSectionTime(section: 6, startHour: 14, startMinute: 30, endHour: 15, endMinute: 20),
        CourseSectionTime(section: 7, startHour: 15, startMinute: 40, endHour: 16, endMinute: 30),
        CourseSectionTime(section: 8, startHour: 16, startMinute: 40, endHour: 17, endMinute: 30),
        CourseSectionTime(section: 9, startHour: 18, startMinute: 30, endHour: 19, endMinute: 20),
        CourseSectionTime(section: 10, startHour: 19, startMinute: 30, endHour: 20, endMinute: 20),
        CourseSectionTime(section: 11, startHour: 20, startMinute: 30, endHour: 21, endMinute: 20),
        CourseSectionTime(section: 12, startHour: 21, startMinute: 30, endHour: 22, endMinute: 20),
      ],
    ),
  ];

  static CourseSchedulePreset? byId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final p in presets) {
      if (p.id == id) return p;
    }
    return null;
  }

  static bool sectionsEqual(
    List<CourseSectionTime> a,
    List<CourseSectionTime> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final sa = a[i];
      final sb = b[i];
      if (sa.section != sb.section ||
          sa.startHour != sb.startHour ||
          sa.startMinute != sb.startMinute ||
          sa.endHour != sb.endHour ||
          sa.endMinute != sb.endMinute) {
        return false;
      }
    }
    return true;
  }
}

class CourseDayOverride {
  final String date; // YYYY-MM-DD
  final int? substituteWeekday; // 1..7, null = holiday / no classes
  final int? substituteWeek; // optional 1..30, null = same week as date
  final String note;

  const CourseDayOverride({
    required this.date,
    this.substituteWeekday,
    this.substituteWeek,
    this.note = '',
  });

  static const List<String> _dayZh = ['一', '二', '三', '四', '五', '六', '日'];

  bool get isHoliday => substituteWeekday == null;

  String get shortBadge {
    if (isHoliday) return '休';
    final wd = substituteWeekday!.clamp(1, 7);
    return '补周${_dayZh[wd - 1]}';
  }

  Map<String, dynamic> toJson() => {
        'date': date,
        'substituteWeekday': substituteWeekday,
        'substituteWeek': substituteWeek,
        'note': note,
      };

  factory CourseDayOverride.fromJson(Map<String, dynamic> json) {
    final rawWd = (json['substituteWeekday'] as num?)?.toInt();
    final rawWk = (json['substituteWeek'] as num?)?.toInt();
    return CourseDayOverride(
      date: (json['date'] as String? ?? '').trim(),
      substituteWeekday: rawWd?.clamp(1, 7),
      substituteWeek: rawWk?.clamp(1, 30),
      note: (json['note'] as String? ?? '').trim(),
    );
  }
}

class CourseItem {
  final String id;
  final String name;
  final String teacher;
  final String location;
  final int weekday; // 1 = Mon .. 7 = Sun
  final int startSection; // 1 .. 12
  final int endSection; // >= startSection
  final List<int> weeks; // sorted positive week numbers
  final int colorValue;
  final String notes;
  final DateTime updatedAt;
  final bool isDeleted;

  const CourseItem({
    required this.id,
    required this.name,
    this.teacher = '',
    this.location = '',
    required this.weekday,
    required this.startSection,
    required this.endSection,
    required this.weeks,
    this.colorValue = 0xFF52669E,
    this.notes = '',
    required this.updatedAt,
    this.isDeleted = false,
  });

  static const List<int> palette = [
    0xFF52669E, // slate blue
    0xFF2E8B7A, // teal
    0xFFD97736, // warm amber
    0xFF7B5EA7, // soft violet
    0xFFC25975, // rose
    0xFF3E7CB1, // cerulean
    0xFF6B8E4E, // sage
    0xFFB36A5E, // terracotta
  ];

  static int colorForName(String name) {
    var hash = 0;
    for (final code in name.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }

  bool occursInWeek(int week) => weeks.contains(week);

  String get sectionLabel =>
      startSection == endSection ? '第$startSection节' : '$startSection-$endSection节';

  String get weeksLabel {
    if (weeks.isEmpty) return '';
    final sorted = [...weeks]..sort();
    if (sorted.length == 1) return '第${sorted.first}周';
    final isContiguous =
        sorted.last - sorted.first + 1 == sorted.length;
    if (isContiguous) return '${sorted.first}-${sorted.last}周';
    final allOdd = sorted.every((w) => w.isOdd);
    final allEven = sorted.every((w) => w.isEven);
    if ((allOdd || allEven) &&
        ((sorted.last - sorted.first) ~/ 2 + 1 == sorted.length)) {
      return '${sorted.first}-${sorted.last}周(${allOdd ? "单" : "双"})';
    }
    return '${sorted.join(",")}周';
  }

  CourseItem copyWith({
    String? id,
    String? name,
    String? teacher,
    String? location,
    int? weekday,
    int? startSection,
    int? endSection,
    List<int>? weeks,
    int? colorValue,
    String? notes,
    DateTime? updatedAt,
    bool? isDeleted,
  }) =>
      CourseItem(
        id: id ?? this.id,
        name: name ?? this.name,
        teacher: teacher ?? this.teacher,
        location: location ?? this.location,
        weekday: weekday ?? this.weekday,
        startSection: startSection ?? this.startSection,
        endSection: endSection ?? this.endSection,
        weeks: weeks ?? this.weeks,
        colorValue: colorValue ?? this.colorValue,
        notes: notes ?? this.notes,
        updatedAt: updatedAt ?? this.updatedAt,
        isDeleted: isDeleted ?? this.isDeleted,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'teacher': teacher,
        'location': location,
        'weekday': weekday,
        'start_section': startSection,
        'end_section': endSection,
        'weeks_json': jsonEncode(weeks),
        'color_value': colorValue,
        'notes': notes,
        'updated_at': updatedAt.toUtc().millisecondsSinceEpoch,
        'is_deleted': isDeleted ? 1 : 0,
      };

  factory CourseItem.fromMap(Map<String, dynamic> map) {
    List<int> parsedWeeks = const [];
    final rawWeeks = map['weeks_json'] as String? ?? '[]';
    try {
      final decoded = jsonDecode(rawWeeks);
      if (decoded is List) {
        parsedWeeks = decoded
            .map((e) => (e as num).toInt())
            .where((w) => w > 0)
            .toSet()
            .toList()
          ..sort();
      }
    } catch (_) {}
    final start = (map['start_section'] as num?)?.toInt() ?? 1;
    final end = (map['end_section'] as num?)?.toInt() ?? start;
    return CourseItem(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      teacher: map['teacher'] as String? ?? '',
      location: map['location'] as String? ?? '',
      weekday: ((map['weekday'] as num?)?.toInt() ?? 1).clamp(1, 7),
      startSection: start.clamp(1, 16),
      endSection: end.clamp(start.clamp(1, 16), 16),
      weeks: parsedWeeks,
      colorValue: (map['color_value'] as num?)?.toInt() ?? 0xFF52669E,
      notes: map['notes'] as String? ?? '',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      isDeleted: ((map['is_deleted'] as num?)?.toInt() ?? 0) == 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'teacher': teacher,
        'location': location,
        'weekday': weekday,
        'startSection': startSection,
        'endSection': endSection,
        'weeks': weeks,
        'colorValue': colorValue,
        'notes': notes,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
        'isDeleted': isDeleted,
      };

  factory CourseItem.fromJson(Map<String, dynamic> json) {
    final rawWeeks = json['weeks'];
    final parsedWeeks = rawWeeks is List
        ? (rawWeeks
            .map((e) => (e as num).toInt())
            .where((w) => w > 0)
            .toSet()
            .toList()
          ..sort())
        : <int>[];
    final start = (json['startSection'] as num?)?.toInt() ?? 1;
    final end = (json['endSection'] as num?)?.toInt() ?? start;
    return CourseItem(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      teacher: json['teacher'] as String? ?? '',
      location: json['location'] as String? ?? '',
      weekday: ((json['weekday'] as num?)?.toInt() ?? 1).clamp(1, 7),
      startSection: start.clamp(1, 16),
      endSection: end.clamp(start.clamp(1, 16), 16),
      weeks: parsedWeeks,
      colorValue: (json['colorValue'] as num?)?.toInt() ??
          colorForName(json['name'] as String? ?? ''),
      notes: json['notes'] as String? ?? '',
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      isDeleted: json['isDeleted'] == true,
    );
  }
}

class CourseTableSettings {
  static const String prefsKey = 'course_table_settings_v1';

  final DateTime semesterStart; // local date (Monday of week 1)
  final int totalWeeks;
  final bool reminderEnabled;
  final int reminderMinutesBefore;
  final List<CourseSectionTime> sections;
  final String semesterName;
  final Map<String, CourseDayOverride> dayOverrides;
  final DateTime updatedAt;

  const CourseTableSettings({
    required this.semesterStart,
    this.totalWeeks = 20,
    this.reminderEnabled = false,
    this.reminderMinutesBefore = 15,
    this.sections = CourseSectionTime.defaultSections,
    this.semesterName = '',
    this.dayOverrides = const {},
    required this.updatedAt,
  });

  bool get isDefaultUntouched => updatedAt.millisecondsSinceEpoch == 0;

  static CourseTableSettings loadFromRaw(String? raw) {
    if (raw == null || raw.isEmpty) return CourseTableSettings.defaults();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return CourseTableSettings.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    return CourseTableSettings.defaults();
  }

  static String dateKey(DateTime date) {
    final d = date.toLocal();
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  CourseDayOverride? overrideForDate(DateTime date) =>
      dayOverrides[dateKey(date)];

  static DateTime mondayOf(DateTime date) {
    final local = date.toLocal();
    final base = DateTime(local.year, local.month, local.day);
    return base.subtract(Duration(days: base.weekday - 1));
  }

  factory CourseTableSettings.defaults([DateTime? now]) {
    final ref = now ?? DateTime.now();
    return CourseTableSettings(
      semesterStart: mondayOf(ref),
      totalWeeks: 20,
      reminderEnabled: false,
      reminderMinutesBefore: 15,
      sections: CourseSectionTime.defaultSections,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  int weekNumberForDate(DateTime date) {
    final local = date.toLocal();
    final target = DateTime(local.year, local.month, local.day);
    final start = DateTime(
      semesterStart.year,
      semesterStart.month,
      semesterStart.day,
    );
    final diffDays = target.difference(start).inDays;
    if (diffDays < 0) return 0;
    return diffDays ~/ 7 + 1;
  }

  DateTime dateForWeekAndDay(int week, int weekday) {
    final start = DateTime(
      semesterStart.year,
      semesterStart.month,
      semesterStart.day,
    );
    return start.add(Duration(days: (week - 1) * 7 + (weekday - 1)));
  }

  CourseSectionTime? sectionTime(int section) {
    for (final s in sections) {
      if (s.section == section) return s;
    }
    return null;
  }

  DateTime? startTimeFor(DateTime date, CourseItem course) {
    final sec = sectionTime(course.startSection);
    if (sec == null) return null;
    final d = date.toLocal();
    return DateTime(d.year, d.month, d.day, sec.startHour, sec.startMinute);
  }

  DateTime? endTimeFor(DateTime date, CourseItem course) {
    final sec = sectionTime(course.endSection);
    if (sec == null) return null;
    final d = date.toLocal();
    return DateTime(d.year, d.month, d.day, sec.endHour, sec.endMinute);
  }

  String timeRangeFor(CourseItem course) {
    final start = sectionTime(course.startSection);
    final end = sectionTime(course.endSection);
    if (start == null || end == null) return course.sectionLabel;
    return '${start.startLabel}-${end.endLabel}';
  }

  List<CourseItem> coursesForDate(DateTime date, List<CourseItem> allCourses) {
    final local = date.toLocal();
    final ov = overrideForDate(local);
    final int effectiveWeek;
    final int effectiveWeekday;
    if (ov != null) {
      if (ov.isHoliday) return const [];
      effectiveWeek = ov.substituteWeek ?? weekNumberForDate(local);
      effectiveWeekday = ov.substituteWeekday!;
    } else {
      effectiveWeek = weekNumberForDate(local);
      effectiveWeekday = local.weekday;
    }
    if (effectiveWeek < 1 || effectiveWeek > totalWeeks) return const [];
    final list = allCourses
        .where(
          (c) =>
              !c.isDeleted &&
              c.weekday == effectiveWeekday &&
              c.occursInWeek(effectiveWeek),
        )
        .toList()
      ..sort((a, b) => a.startSection.compareTo(b.startSection));
    return list;
  }

  CourseTableSettings copyWith({
    DateTime? semesterStart,
    int? totalWeeks,
    bool? reminderEnabled,
    int? reminderMinutesBefore,
    List<CourseSectionTime>? sections,
    String? semesterName,
    Map<String, CourseDayOverride>? dayOverrides,
    DateTime? updatedAt,
  }) =>
      CourseTableSettings(
        semesterStart: semesterStart ?? this.semesterStart,
        totalWeeks: totalWeeks ?? this.totalWeeks,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderMinutesBefore:
            reminderMinutesBefore ?? this.reminderMinutesBefore,
        sections: sections ?? this.sections,
        semesterName: semesterName ?? this.semesterName,
        dayOverrides: dayOverrides ?? this.dayOverrides,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'semesterStart': dateKey(semesterStart),
        'totalWeeks': totalWeeks,
        'reminderEnabled': reminderEnabled,
        'reminderMinutesBefore': reminderMinutesBefore,
        'sections': sections.map((s) => s.toJson()).toList(),
        'semesterName': semesterName,
        'dayOverrides': dayOverrides.map((k, v) => MapEntry(k, v.toJson())),
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
      };

  factory CourseTableSettings.fromJson(Map<String, dynamic> json) {
    DateTime start = mondayOf(DateTime.now());
    final rawDate = json['semesterStart'] as String? ?? '';
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(rawDate);
    if (m != null) {
      start = DateTime(
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
      );
    }
    final rawSections = json['sections'];
    final parsedSections = rawSections is List && rawSections.isNotEmpty
        ? rawSections
            .whereType<Map>()
            .map((e) => CourseSectionTime.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : CourseSectionTime.defaultSections;
    final parsedOverrides = <String, CourseDayOverride>{};
    final rawOverrides = json['dayOverrides'];
    if (rawOverrides is Map) {
      rawOverrides.forEach((key, value) {
        if (value is Map) {
          final ov = CourseDayOverride.fromJson(Map<String, dynamic>.from(value));
          final k = ov.date.isNotEmpty ? ov.date : key.toString().trim();
          if (k.isNotEmpty) {
            parsedOverrides[k] = CourseDayOverride(
              date: k,
              substituteWeekday: ov.substituteWeekday,
              substituteWeek: ov.substituteWeek,
              note: ov.note,
            );
          }
        }
      });
    }
    return CourseTableSettings(
      semesterStart: start,
      totalWeeks: ((json['totalWeeks'] as num?)?.toInt() ?? 20).clamp(1, 30),
      reminderEnabled: json['reminderEnabled'] == true,
      reminderMinutesBefore:
          ((json['reminderMinutesBefore'] as num?)?.toInt() ?? 15).clamp(0, 120),
      sections: parsedSections,
      semesterName: (json['semesterName'] as String? ?? '').trim(),
      dayOverrides: parsedOverrides,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
    );
  }
}
