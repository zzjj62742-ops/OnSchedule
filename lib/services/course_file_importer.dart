import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:uuid/uuid.dart';

import '../models/course_item.dart';
import 'course_parser.dart';

class WakeUpImportResult {
  final List<CourseItem> courses;
  final List<CourseSectionTime>? sections;
  final DateTime? semesterStart;
  final int? totalWeeks;
  final String? tableName;

  const WakeUpImportResult({
    required this.courses,
    this.sections,
    this.semesterStart,
    this.totalWeeks,
    this.tableName,
  });
}

class CourseFileImporter {
  CourseFileImporter._();

  static const _uuid = Uuid();

  /// Parses a WakeUp 课程表 (`.wakeup_schedule`) file consisting of 5
  /// newline-separated JSON values:
  /// 1) global settings, 2) time slots, 3) semester metadata,
  /// 4) course base list, 5) course detail/schedule list.
  static WakeUpImportResult parseWakeUpSchedule(String rawContent) {
    final cleaned = rawContent.replaceFirst('\uFEFF', '');
    final lines = cleaned
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 5) {
      throw const FormatException('WakeUp 课表文件格式不正确（应包含 5 行 JSON 数据）');
    }

    // Line 2: bell schedule (List<TimeDetailBean>)
    List<CourseSectionTime>? sections;
    try {
      final rawTimes = jsonDecode(lines[1]);
      if (rawTimes is List) {
        final parsed = <CourseSectionTime>[];
        for (final item in rawTimes) {
          if (item is! Map) continue;
          final node = (item['node'] as num?)?.toInt() ?? 0;
          if (node < 1 || node > 16) continue;
          final start = _parseHm(item['startTime']?.toString() ?? '');
          final end = _parseHm(item['endTime']?.toString() ?? '');
          if (start == null || end == null) continue;
          if (start.hour == 0 &&
              start.minute == 0 &&
              end.hour == 0 &&
              end.minute == 0) {
            continue;
          }
          parsed.add(
            CourseSectionTime(
              section: node,
              startHour: start.hour,
              startMinute: start.minute,
              endHour: end.hour,
              endMinute: end.minute,
            ),
          );
        }
        if (parsed.isNotEmpty) {
          parsed.sort((a, b) => a.section.compareTo(b.section));
          sections = parsed;
        }
      }
    } catch (_) {}

    // Line 3: semester metadata (TableBean)
    DateTime? semesterStart;
    int? totalWeeks;
    String? tableName;
    try {
      final rawMeta = jsonDecode(lines[2]);
      if (rawMeta is Map) {
        final rawDate = rawMeta['startDate']?.toString() ?? '';
        final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(rawDate);
        if (m != null) {
          semesterStart = CourseTableSettings.mondayOf(
            DateTime(
              int.parse(m.group(1)!),
              int.parse(m.group(2)!),
              int.parse(m.group(3)!),
            ),
          );
        }
        final mw = (rawMeta['maxWeek'] as num?)?.toInt();
        if (mw != null && mw >= 1) totalWeeks = mw.clamp(1, 30);
        final tn = rawMeta['tableName']?.toString().trim();
        if (tn != null && tn.isNotEmpty) tableName = tn;
      }
    } catch (_) {}

    // Line 4: course base info (List<CourseBaseBean>)
    final baseById = <String, ({String name, int color, String note})>{};
    final rawBases = jsonDecode(lines[3]);
    if (rawBases is List) {
      for (final item in rawBases) {
        if (item is! Map) continue;
        final id = item['id']?.toString() ?? '';
        final name = (item['courseName']?.toString() ?? '').trim();
        if (id.isEmpty || name.isEmpty) continue;
        final color = _parseHexColor(item['color']?.toString()) ??
            CourseItem.colorForName(name);
        final note = (item['note']?.toString() ?? '').trim();
        baseById[id] = (name: name, color: color, note: note);
      }
    }

    // Line 5: course details (List<CourseDetailBean>)
    final now = DateTime.now().toUtc();
    final courses = <CourseItem>[];
    final dedup = <String>{};
    final rawDetails = jsonDecode(lines[4]);
    if (rawDetails is List) {
      for (final item in rawDetails) {
        if (item is! Map) continue;
        final id = item['id']?.toString() ?? '';
        final base = baseById[id];
        if (base == null) continue;
        final weekday = ((item['day'] as num?)?.toInt() ?? 1).clamp(1, 7);
        final startNode =
            ((item['startNode'] as num?)?.toInt() ?? 1).clamp(1, 16);
        final step = ((item['step'] as num?)?.toInt() ?? 1).clamp(1, 16);
        final endNode = (startNode + step - 1).clamp(startNode, 16);
        final startWeek =
            ((item['startWeek'] as num?)?.toInt() ?? 1).clamp(1, 30);
        final endWeek =
            ((item['endWeek'] as num?)?.toInt() ?? startWeek).clamp(startWeek, 30);
        final type = (item['type'] as num?)?.toInt() ?? 0; // 0=all, 1=odd, 2=even
        final weeks = <int>[];
        for (var w = startWeek; w <= endWeek; w++) {
          if (type == 1 && w.isEven) continue;
          if (type == 2 && w.isOdd) continue;
          weeks.add(w);
        }
        if (weeks.isEmpty) continue;
        final room = (item['room']?.toString() ?? '').trim();
        final teacher = (item['teacher']?.toString() ?? '').trim();
        final key =
            '${base.name}|$weekday|$startNode|$endNode|${weeks.join(",")}|$room';
        if (!dedup.add(key)) continue;
        courses.add(
          CourseItem(
            id: _uuid.v4(),
            name: base.name,
            teacher: teacher,
            location: room,
            weekday: weekday,
            startSection: startNode,
            endSection: endNode,
            weeks: weeks,
            colorValue: base.color,
            notes: base.note,
            updatedAt: now,
          ),
        );
      }
    }

    courses.sort((a, b) {
      final w = a.weekday.compareTo(b.weekday);
      return w != 0 ? w : a.startSection.compareTo(b.startSection);
    });

    return WakeUpImportResult(
      courses: courses,
      sections: sections,
      semesterStart: semesterStart,
      totalWeeks: totalWeeks,
      tableName: tableName,
    );
  }

  /// Parses an Excel `.xlsx` timetable file in pure Dart (via `package:archive`)
  /// and delegates table recognition to [CourseParser.parseWebViewPayload].
  static List<CourseItem> parseXlsx(
    List<int> bytes, {
    int defaultTotalWeeks = 16,
  }) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (e) {
      throw FormatException('无法解压 .xlsx 文件：$e');
    }

    ArchiveFile? sharedFile;
    ArchiveFile? sheetFile;
    for (final file in archive.files) {
      final lower = file.name.toLowerCase().replaceAll('\\', '/');
      if (lower == 'xl/sharedstrings.xml') {
        sharedFile = file;
      } else if (lower == 'xl/worksheets/sheet1.xml') {
        sheetFile = file;
      } else if (sheetFile == null &&
          lower.startsWith('xl/worksheets/sheet') &&
          lower.endsWith('.xml')) {
        sheetFile = file;
      }
    }

    if (sheetFile == null) {
      throw const FormatException('.xlsx 文件中未找到工作表');
    }

    final sharedStrings = <String>[];
    if (sharedFile != null) {
      final ssXml = _decodeArchiveText(sharedFile);
      final siPattern = RegExp(r'<si\b[^>]*>([\s\S]*?)</si>');
      final tPattern = RegExp(r'<t\b[^>]*>([\s\S]*?)</t>');
      for (final si in siPattern.allMatches(ssXml)) {
        final buf = StringBuffer();
        for (final t in tPattern.allMatches(si.group(1)!)) {
          buf.write(_unescapeXml(t.group(1)!));
        }
        sharedStrings.add(buf.toString());
      }
    }

    final sheetXml = _decodeArchiveText(sheetFile);

    // Parse merged cell ranges
    final mergeSpans = <String, ({int rowSpan, int colSpan})>{};
    final coveredCells = <String>{};
    final mergePattern = RegExp(r'<mergeCell\b[^>]*ref="([^"]+)"');
    for (final m in mergePattern.allMatches(sheetXml)) {
      final parts = m.group(1)!.split(':');
      if (parts.length != 2) continue;
      final a = _parseCellRef(parts[0]);
      final b = _parseCellRef(parts[1]);
      if (a == null || b == null) continue;
      final r1 = a.row < b.row ? a.row : b.row;
      final r2 = a.row > b.row ? a.row : b.row;
      final c1 = a.col < b.col ? a.col : b.col;
      final c2 = a.col > b.col ? a.col : b.col;
      mergeSpans['$r1:$c1'] = (rowSpan: r2 - r1 + 1, colSpan: c2 - c1 + 1);
      for (var r = r1; r <= r2; r++) {
        for (var c = c1; c <= c2; c++) {
          if (r != r1 || c != c1) coveredCells.add('$r:$c');
        }
      }
    }

    // Parse rows and cells into a sparse coordinate map
    final cellTexts = <int, Map<int, String>>{};
    var maxRow = 0;
    var maxCol = 0;

    final rowPattern = RegExp(r'<row\b[^>]*>([\s\S]*?)</row>');
    final cellPattern = RegExp(r'<c\b([^>]*?)(?:/>|>([\s\S]*?)</c>)');
    final refAttr = RegExp(r'\br="([A-Za-z]+\d+)"');
    final typeAttr = RegExp(r'\bt="([^"]+)"');
    final vPattern = RegExp(r'<v\b[^>]*>([\s\S]*?)</v>');
    final tPattern = RegExp(r'<t\b[^>]*>([\s\S]*?)</t>');

    for (final rm in rowPattern.allMatches(sheetXml)) {
      final rowBody = rm.group(1)!;
      for (final cm in cellPattern.allMatches(rowBody)) {
        final attrs = cm.group(1) ?? '';
        final body = cm.group(2) ?? '';
        final refMatch = refAttr.firstMatch(attrs);
        if (refMatch == null) continue;
        final coord = _parseCellRef(refMatch.group(1)!);
        if (coord == null) continue;

        final tMatch = typeAttr.firstMatch(attrs);
        final cellType = tMatch?.group(1) ?? '';
        String value = '';
        if (cellType == 's') {
          final vm = vPattern.firstMatch(body);
          final idx = int.tryParse(vm?.group(1)?.trim() ?? '');
          if (idx != null && idx >= 0 && idx < sharedStrings.length) {
            value = sharedStrings[idx];
          }
        } else if (cellType == 'inlineStr') {
          final buf = StringBuffer();
          for (final tm in tPattern.allMatches(body)) {
            buf.write(_unescapeXml(tm.group(1)!));
          }
          value = buf.toString();
        } else {
          final vm = vPattern.firstMatch(body);
          if (vm != null) {
            value = _unescapeXml(vm.group(1)!);
          }
        }

        final trimmed = value.replaceAll('\r', '').trim();
        cellTexts.putIfAbsent(coord.row, () => <int, String>{})[coord.col] =
            trimmed;
        if (coord.row > maxRow) maxRow = coord.row;
        if (coord.col > maxCol) maxCol = coord.col;
      }
    }

    if (maxRow == 0 || maxCol == 0) return const [];

    final tableRows = <List<Map<String, dynamic>>>[];
    for (var r = 1; r <= maxRow; r++) {
      final rowCells = <Map<String, dynamic>>[];
      for (var c = 1; c <= maxCol; c++) {
        final key = '$r:$c';
        if (coveredCells.contains(key)) continue;
        final span = mergeSpans[key];
        final text = cellTexts[r]?[c] ?? '';
        rowCells.add({
          'text': text,
          'colSpan': span?.colSpan ?? 1,
          'rowSpan': span?.rowSpan ?? 1,
          'isHeader': r == 1,
        });
      }
      if (rowCells.any((cell) => (cell['text'] as String).isNotEmpty)) {
        tableRows.add(rowCells);
      }
    }

    if (tableRows.length < 2) return const [];
    final payload = jsonEncode({
      'url': 'file://xlsx',
      'tables': [
        {'rows': tableRows},
      ],
    });
    return CourseParser.parseWebViewPayload(
      payload,
      defaultTotalWeeks: defaultTotalWeeks,
    );
  }

  static String _decodeArchiveText(ArchiveFile file) {
    final content = file.content;
    if (content is List<int>) {
      return utf8.decode(content, allowMalformed: true);
    }
    return utf8.decode(const [], allowMalformed: true);
  }

  static ({int hour, int minute})? _parseHm(String raw) {
    final m = RegExp(r'^(\d{1,2}):(\d{1,2})$').firstMatch(raw.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!).clamp(0, 23);
    final min = int.parse(m.group(2)!).clamp(0, 59);
    return (hour: h, minute: min);
  }

  static int? _parseHexColor(String? raw) {
    if (raw == null) return null;
    var s = raw.trim().replaceFirst('#', '');
    if (s.length == 6) s = 'FF$s';
    if (s.length != 8) return null;
    return int.tryParse(s, radix: 16);
  }

  static ({int row, int col})? _parseCellRef(String ref) {
    final m = RegExp(r'^([A-Za-z]+)(\d+)$').firstMatch(ref.trim());
    if (m == null) return null;
    final colLetters = m.group(1)!.toUpperCase();
    var col = 0;
    for (final unit in colLetters.codeUnits) {
      col = col * 26 + (unit - 64);
    }
    final row = int.tryParse(m.group(2)!);
    if (row == null || row < 1 || col < 1) return null;
    return (row: row, col: col);
  }

  static String _unescapeXml(String raw) {
    var s = raw
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');
    s = s.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) {
      final code = int.tryParse(m.group(1)!, radix: 16);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });
    s = s.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
      final code = int.tryParse(m.group(1)!);
      return code != null ? String.fromCharCode(code) : m.group(0)!;
    });
    return s;
  }
}
