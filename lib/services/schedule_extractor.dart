import '../models/planning.dart';
import '../models/task_item.dart';

class ExtractedTaskDraft {
  String title;
  DateTime? dueDate;
  DateTime? reminderAt;
  String notes;
  TaskPriority priority;
  bool selected;

  ExtractedTaskDraft({
    required this.title,
    this.dueDate,
    this.reminderAt,
    this.notes = '',
    this.priority = TaskPriority.none,
    this.selected = true,
  });
}

class ScheduleExtractor {
  ScheduleExtractor._();

  static final _bulletPrefix =
      RegExp(r'^\s*(?:[-*•·▪◦]+|\d+[.)、）]|\([一二三四五六七八九十\d]+\)|[一二三四五六七八九十]+[、.．])\s*');

  static final _urgencyRe = RegExp(r'紧急|ddl|截止|务必|重要|urgent|asap', caseSensitive: false);

  static final _fieldRe = RegExp(r'^\s*(主题|事件|事项|内容|会议|活动|标题|时间|日期|截止|地点|地址|备注)\s*[:：]\s*(.+)$');

  static final _explicitDateRe = RegExp(
    r'(?:(\d{4})\s*[年\-/.]\s*)?(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]?|(\d{4})\s*[-/]\s*(\d{1,2})\s*[-/]\s*(\d{1,2})|\b(\d{1,2})\s*[/]\s*(\d{1,2})\b',
  );

  static final _relDateRe = RegExp(
    r'(大后天|后天|明天|今天|下周[一二三四五六日天]|本周[一二三四五六日天]|星期[一二三四五六日天]|周[一二三四五六日天])',
  );

  static final _timeRangeRe = RegExp(
    r'(凌晨|早上|上午|中午|下午|晚上)?\s*(\d{1,2}|[一二两三四五六七八九十]{1,2})\s*(?:[:：](\d{2})|[点时](半|\d{1,2}分?)?)(?:\s*[-–~至到]\s*(?:凌晨|早上|上午|中午|下午|晚上)?\s*\d{1,2}\s*(?:[:：]\d{2}|[点时](?:半|\d{1,2}分?)?))?',
  );

  static final _locationInlineRe = RegExp(r'(?:地点|地址|在|于)\s*[:：]?\s*([^\s,，。;；]{2,24})');

  static List<ExtractedTaskDraft> extractFromText(String rawText, DateTime now) {
    final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (normalized.isEmpty) return [];

    final lines = normalized
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return [];

    // Detect structured single-event notice (e.g. "主题：...\n时间：...\n地点：...")
    var fieldCount = 0;
    String? structTitle;
    String? structTime;
    String? structLoc;
    final structNotes = <String>[];
    for (final line in lines) {
      final m = _fieldRe.firstMatch(line);
      if (m == null) continue;
      fieldCount++;
      final key = m.group(1)!;
      final val = m.group(2)!.trim();
      if (key == '主题' || key == '事件' || key == '事项' || key == '内容' ||
          key == '会议' || key == '活动' || key == '标题') {
        structTitle = structTitle == null ? val : '$structTitle · $val';
      } else if (key == '时间' || key == '日期' || key == '截止') {
        structTime = structTime == null ? val : '$structTime $val';
      } else if (key == '地点' || key == '地址') {
        structLoc = val;
      } else {
        structNotes.add('$key：$val');
      }
    }

    if (fieldCount >= 2 && (structTitle != null || structTime != null)) {
      final combinedForDate = structTime ?? normalized;
      final dt = _extractDateTime(combinedForDate, now);
      final title = (structTitle ?? lines.first).trim();
      final notesParts = <String>[
        if (structLoc != null && structLoc.isNotEmpty) '地点：$structLoc',
        ...structNotes,
      ];
      return [
        ExtractedTaskDraft(
          title: title.isEmpty ? '新日程' : title,
          dueDate: dt.due,
          reminderAt: dt.reminder,
          notes: notesParts.join('\n'),
          priority: _urgencyRe.hasMatch(normalized)
              ? TaskPriority.high
              : TaskPriority.none,
        ),
      ];
    }

    // Multi-line or bulleted list extraction
    final drafts = <ExtractedTaskDraft>[];
    for (final rawLine in lines) {
      var line = rawLine.replaceFirst(_bulletPrefix, '').trim();
      if (line.isEmpty) continue;
      final dt = _extractDateTime(line, now);
      final locMatch = _locationInlineRe.firstMatch(line);
      var note = '';
      if (locMatch != null && line.contains('地点')) {
        note = '地点：${locMatch.group(1)!.trim()}';
      }
      var title = line;
      if (dt.matchedDateText != null) {
        title = title.replaceFirst(dt.matchedDateText!, ' ');
      }
      if (dt.matchedTimeText != null) {
        title = title.replaceFirst(dt.matchedTimeText!, ' ');
      }
      title = title
          .replaceAll(RegExp(r'\s{2,}'), ' ')
          .replaceAll(RegExp(r'^[,，。；;:：\s\-]+|[,，。；;:：\s\-]+$'), '')
          .trim();
      if (title.isEmpty) title = line;
      drafts.add(
        ExtractedTaskDraft(
          title: title,
          dueDate: dt.due,
          reminderAt: dt.reminder,
          notes: note,
          priority: _urgencyRe.hasMatch(line)
              ? TaskPriority.high
              : TaskPriority.none,
        ),
      );
    }
    return drafts;
  }

  static int _zhToInt(String s) {
    final direct = int.tryParse(s);
    if (direct != null) return direct;
    const map = {
      '零': 0, '一': 1, '二': 2, '两': 2, '三': 3, '四': 4,
      '五': 5, '六': 6, '七': 7, '八': 8, '九': 9, '十': 10,
      '十一': 11, '十二': 12,
    };
    return map[s] ?? -1;
  }

  static ({DateTime? due, DateTime? reminder, String? matchedDateText, String? matchedTimeText})
      _extractDateTime(String text, DateTime now) {
    DateTime? dateOnly;
    String? matchedDate;

    final em = _explicitDateRe.firstMatch(text);
    if (em != null) {
      matchedDate = em.group(0);
      int y = now.year;
      int m = 0;
      int d = 0;
      if (em.group(2) != null && em.group(3) != null) {
        y = em.group(1) != null ? int.parse(em.group(1)!) : now.year;
        m = int.parse(em.group(2)!);
        d = int.parse(em.group(3)!);
      } else if (em.group(4) != null && em.group(5) != null && em.group(6) != null) {
        y = int.parse(em.group(4)!);
        m = int.parse(em.group(5)!);
        d = int.parse(em.group(6)!);
      } else if (em.group(7) != null && em.group(8) != null) {
        m = int.parse(em.group(7)!);
        d = int.parse(em.group(8)!);
      }
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        var candidate = DateTime(y, m, d);
        if (em.group(1) == null && em.group(4) == null) {
          final today = DateTime(now.year, now.month, now.day);
          if (candidate.isBefore(today)) {
            candidate = DateTime(y + 1, m, d);
          }
        }
        dateOnly = candidate;
      }
    }

    if (dateOnly == null) {
      final rm = _relDateRe.firstMatch(text);
      if (rm != null) {
        matchedDate = rm.group(0);
        final token = matchedDate!;
        var offset = 0;
        if (token == '今天') {
          offset = 0;
        } else if (token == '明天') {
          offset = 1;
        } else if (token == '后天') {
          offset = 2;
        } else if (token == '大后天') {
          offset = 3;
        } else {
          final wdChar = token
              .replaceAll('天', '日')
              .replaceAll('星期', '周')
              .split('周')
              .last;
          final idx = '一二三四五六日'.indexOf(wdChar);
          if (idx >= 0) {
            final targetWd = idx + 1;
            offset = targetWd - now.weekday;
            if (token.startsWith('下')) {
              offset += 7;
            } else if (!token.startsWith('本') && offset < 0) {
              offset += 7;
            }
          }
        }
        dateOnly = DateTime(now.year, now.month, now.day + offset);
      }
    }

    String? matchedTime;
    int? hour;
    int? minute;
    final tm = _timeRangeRe.firstMatch(text);
    if (tm != null) {
      final hasExplicitSep =
          tm.group(0)!.contains(':') ||
          tm.group(0)!.contains('：') ||
          tm.group(0)!.contains('点') ||
          tm.group(0)!.contains('时');
      if (hasExplicitSep) {
        final period = tm.group(1);
        final h = _zhToInt(tm.group(2)!);
        final mRaw = tm.group(3) ?? tm.group(4) ?? '0';
        final m = mRaw == '半'
            ? 30
            : (int.tryParse(mRaw.replaceAll('分', '')) ?? 0);
        if (h >= 0 && h <= 23 && m >= 0 && m <= 59) {
          var adjH = h;
          if (['下午', '晚上', '中午'].contains(period) &&
              adjH < 12 &&
              !(period == '中午' && adjH >= 10)) {
            adjH += 12;
          }
          if (period == '凌晨' && adjH == 12) adjH = 0;
          hour = adjH;
          minute = m;
          matchedTime = tm.group(0);
        }
      }
    }

    if (dateOnly == null && hour == null) {
      return (due: null, reminder: null, matchedDateText: null, matchedTimeText: null);
    }

    if (dateOnly != null && hour == null) {
      return (
        due: dateOnlyDue(dateOnly),
        reminder: null,
        matchedDateText: matchedDate,
        matchedTimeText: null,
      );
    }

    final baseDay = dateOnly ?? DateTime(now.year, now.month, now.day);
    var combined = DateTime(baseDay.year, baseDay.month, baseDay.day, hour!, minute!);
    if (dateOnly == null && !combined.isAfter(now)) {
      combined = combined.add(const Duration(days: 1));
    }
    return (
      due: combined,
      reminder: combined.isAfter(now) ? combined : null,
      matchedDateText: matchedDate,
      matchedTimeText: matchedTime,
    );
  }
}
