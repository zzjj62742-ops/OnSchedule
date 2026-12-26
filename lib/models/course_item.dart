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
  final DateTime semesterStart; // local date (Monday of week 1)
  final int totalWeeks;
  final bool reminderEnabled;
  final int reminderMinutesBefore;
  final List<CourseSectionTime> sections;
  final DateTime updatedAt;

  const CourseTableSettings({
    required this.semesterStart,
    this.totalWeeks = 20,
    this.reminderEnabled = false,
    this.reminderMinutesBefore = 15,
    this.sections = CourseSectionTime.defaultSections,
    required this.updatedAt,
  });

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
    final week = weekNumberForDate(local);
    if (week < 1 || week > totalWeeks) return const [];
    final list = allCourses
        .where(
          (c) => !c.isDeleted && c.weekday == local.weekday && c.occursInWeek(week),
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
    DateTime? updatedAt,
  }) =>
      CourseTableSettings(
        semesterStart: semesterStart ?? this.semesterStart,
        totalWeeks: totalWeeks ?? this.totalWeeks,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderMinutesBefore:
            reminderMinutesBefore ?? this.reminderMinutesBefore,
        sections: sections ?? this.sections,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'semesterStart':
            '${semesterStart.year.toString().padLeft(4, '0')}-${semesterStart.month.toString().padLeft(2, '0')}-${semesterStart.day.toString().padLeft(2, '0')}',
        'totalWeeks': totalWeeks,
        'reminderEnabled': reminderEnabled,
        'reminderMinutesBefore': reminderMinutesBefore,
        'sections': sections.map((s) => s.toJson()).toList(),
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
    return CourseTableSettings(
      semesterStart: start,
      totalWeeks: ((json['totalWeeks'] as num?)?.toInt() ?? 20).clamp(1, 30),
      reminderEnabled: json['reminderEnabled'] == true,
      reminderMinutesBefore:
          ((json['reminderMinutesBefore'] as num?)?.toInt() ?? 15).clamp(0, 120),
      sections: parsedSections,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
    );
  }
}
