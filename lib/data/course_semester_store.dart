import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/course_item.dart';

class CourseSemesterArchive {
  final String id;
  final String name;
  final CourseTableSettings settings;
  final List<CourseItem> courses;
  final DateTime archivedAt;

  const CourseSemesterArchive({
    required this.id,
    required this.name,
    required this.settings,
    required this.courses,
    required this.archivedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'settings': settings.toJson(),
        'courses': courses.map((c) => c.toJson()).toList(),
        'archivedAt': archivedAt.toUtc().millisecondsSinceEpoch,
      };

  factory CourseSemesterArchive.fromJson(Map<String, dynamic> json) {
    final rawSettings = json['settings'];
    final settings = rawSettings is Map
        ? CourseTableSettings.fromJson(Map<String, dynamic>.from(rawSettings))
        : CourseTableSettings.defaults();
    final rawCourses = json['courses'];
    final courses = rawCourses is List
        ? rawCourses
            .whereType<Map>()
            .map((e) => CourseItem.fromJson(Map<String, dynamic>.from(e)))
            .where((c) => !c.isDeleted)
            .toList()
        : const <CourseItem>[];
    return CourseSemesterArchive(
      id: (json['id'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? '').trim(),
      settings: settings,
      courses: courses,
      archivedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['archivedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
    );
  }
}

class CourseSemesterStore {
  CourseSemesterStore._();

  static const String _kArchivesKey = 'course_semester_archives_v1';

  static Future<List<CourseSemesterArchive>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kArchivesKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (e) =>
                CourseSemesterArchive.fromJson(Map<String, dynamic>.from(e)),
          )
          .where((a) => a.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<CourseSemesterArchive>> saveArchive(
    CourseSemesterArchive archive,
  ) async {
    final existing = await loadAll();
    final updated = <CourseSemesterArchive>[
      archive,
      ...existing.where((a) => a.id != archive.id),
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kArchivesKey,
      jsonEncode(updated.map((a) => a.toJson()).toList()),
    );
    return updated;
  }

  static Future<void> replaceAll(List<CourseSemesterArchive> archives) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kArchivesKey,
      jsonEncode(archives.map((a) => a.toJson()).toList()),
    );
  }

  static List<CourseSemesterArchive> mergeArchives(
    List<CourseSemesterArchive> local,
    List<CourseSemesterArchive> remote,
  ) {
    final byId = <String, CourseSemesterArchive>{};
    for (final a in local) {
      if (a.id.isNotEmpty) byId[a.id] = a;
    }
    for (final a in remote) {
      if (a.id.isEmpty) continue;
      final existing = byId[a.id];
      if (existing == null || a.archivedAt.isAfter(existing.archivedAt)) {
        byId[a.id] = a;
      }
    }
    final merged = byId.values.toList()
      ..sort((a, b) => b.archivedAt.compareTo(a.archivedAt));
    return merged;
  }

  static Future<List<CourseSemesterArchive>> deleteArchive(String id) async {
    final existing = await loadAll();
    final updated = existing.where((a) => a.id != id).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kArchivesKey,
      jsonEncode(updated.map((a) => a.toJson()).toList()),
    );
    return updated;
  }
}
