import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../models/course_item.dart';

class LinkedCourseLink {
  final String name;
  final String url;
  final String semester;
  final String teacher;

  const LinkedCourseLink({
    required this.name,
    required this.url,
    this.semester = '',
    this.teacher = '',
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'url': url,
        'semester': semester,
        'teacher': teacher,
      };
}

class CourseParser {
  CourseParser._();

  static const _uuid = Uuid();

  /// JavaScript snippet injected into the in-app WebView (inspired by recursive
  /// frame traversal) to extract every HTML table from the main document and
  /// all same-origin iframes/frames into a compact JSON payload.
  static const String webViewExtractTablesJs = r'''
(function() {
  function collectDocs(doc, out) {
    if (!doc) return;
    out.push(doc);
    var frames = [];
    try { frames = Array.from(doc.querySelectorAll('iframe, frame')); } catch (e) {}
    for (var i = 0; i < frames.length; i++) {
      try {
        var child = frames[i].contentDocument || (frames[i].contentWindow && frames[i].contentWindow.document);
        if (child && out.indexOf(child) === -1) collectDocs(child, out);
      } catch (e) {}
    }
  }
  var docs = [];
  collectDocs(document, docs);
  var tables = [];
  for (var d = 0; d < docs.length; d++) {
    var tbls = [];
    try { tbls = Array.from(docs[d].querySelectorAll('table')); } catch (e) {}
    for (var t = 0; t < tbls.length; t++) {
      var rows = [];
      var trs = Array.from(tbls[t].querySelectorAll('tr'));
      for (var r = 0; r < trs.length; r++) {
        var cells = [];
        var tds = Array.from(trs[r].children).filter(function(el) {
          return el.tagName === 'TD' || el.tagName === 'TH';
        });
        for (var c = 0; c < tds.length; c++) {
          var cellEl = tds[c];
          var text = '';
          var blocks = Array.from(cellEl.querySelectorAll('div.timetable_con, div.kbcontent, div.kbcontent1, div.item'));
          if (blocks.length > 1) {
            text = blocks.map(function(b) {
              return (b.innerText || b.textContent || '').replace(/\r/g, '').trim();
            }).filter(Boolean).join('\n\n');
          } else if (cellEl.querySelector('hr')) {
            text = (cellEl.innerHTML || '')
              .replace(/<br\s*\/?>/gi, '\n')
              .replace(/<hr\b[^>]*>/gi, '\n\n---\n\n')
              .replace(/<[^>]+>/g, '')
              .replace(/&nbsp;/gi, ' ')
              .replace(/\r/g, '')
              .trim();
          } else {
            text = (cellEl.innerText || cellEl.textContent || '').replace(/\r/g, '').trim();
          }
          cells.push({
            text: text,
            colSpan: cellEl.colSpan || 1,
            rowSpan: cellEl.rowSpan || 1,
            isHeader: cellEl.tagName === 'TH'
          });
        }
        if (cells.length > 0) rows.push(cells);
      }
      if (rows.length >= 2) tables.push({ rows: rows });
    }
  }
  var cards = [];
  for (var d2 = 0; d2 < docs.length; d2++) {
    var els = [];
    try {
      els = Array.from(docs[d2].querySelectorAll('[class*="timetable"], [class*="kbcontent"], [class*="course-item"], [class*="course-card"]'));
    } catch (e) {}
    for (var k = 0; k < els.length; k++) {
      var el = els[k];
      if (el.closest && el.closest('table')) continue;
      var ctext = (el.innerText || el.textContent || '').replace(/\r/g, '').trim();
      if (ctext.length >= 6 && ctext.length <= 400) cards.push(ctext);
    }
  }
  var detailLinks = [];
  var seenLinks = {};
  for (var d3 = 0; d3 < docs.length; d3++) {
    var doc3 = docs[d3];
    var tbls3 = [];
    try { tbls3 = Array.from(doc3.querySelectorAll('table')); } catch (e) {}
    for (var t3 = 0; t3 < tbls3.length; t3++) {
      var trs3 = Array.from(tbls3[t3].querySelectorAll('tr'));
      if (trs3.length < 2) continue;
      var hdrs = [];
      var nameCol = -1;
      var semCol = -1;
      var teacherCol = -1;
      var firstCells = Array.from(trs3[0].children).filter(function(el) {
        return el.tagName === 'TD' || el.tagName === 'TH';
      });
      for (var hc = 0; hc < firstCells.length; hc++) {
        var ht = (firstCells[hc].textContent || '').replace(/\s+/g, '');
        hdrs.push(ht);
        if (nameCol < 0 && (ht.indexOf('课程名') >= 0 || ht === '课程')) nameCol = hc;
        if (semCol < 0 && ht.indexOf('学期') >= 0) semCol = hc;
        if (teacherCol < 0 && (ht.indexOf('教师') >= 0 || ht.indexOf('老师') >= 0)) teacherCol = hc;
      }
      for (var r3 = 0; r3 < trs3.length; r3++) {
        var rowEl = trs3[r3];
        var anchors = Array.from(rowEl.querySelectorAll('a'));
        var targetUrl = '';
        for (var ai = 0; ai < anchors.length; ai++) {
          var a = anchors[ai];
          var at = (a.textContent || '').replace(/\s+/g, '');
          var href = a.getAttribute('href') || '';
          var onclick = a.getAttribute('onclick') || '';
          var isDetail = /查看|上课时间|时间地点/.test(at) || /coursetime/i.test(href) || /coursetime/i.test(onclick);
          if (!isDetail) continue;
          var candidate = '';
          if (href && href !== '#' && !/^javascript:/i.test(href)) {
            candidate = href;
          } else {
            var qm = onclick.match(/['"]((?:\/|https?:\/\/)[^'"]+)['"]/);
            if (qm) candidate = qm[1];
          }
          if (candidate) {
            try {
              targetUrl = new URL(candidate, doc3.baseURI || location.href).href;
              break;
            } catch (e) {}
          }
        }
        if (!targetUrl || seenLinks[targetUrl]) continue;
        var rowCells = Array.from(rowEl.children).filter(function(el) {
          return el.tagName === 'TD' || el.tagName === 'TH';
        });
        var cellTexts = rowCells.map(function(el) {
          return (el.textContent || '').replace(/\s+/g, ' ').trim();
        });
        var cname = '';
        if (nameCol >= 0 && nameCol < cellTexts.length) {
          cname = cellTexts[nameCol];
        } else {
          for (var ci = 0; ci < cellTexts.length; ci++) {
            var ct = cellTexts[ci];
            if (ct.length < 2) continue;
            if (/^\d+$/.test(ct)) continue;
            if (/^\d+\.\d+$/.test(ct)) continue;
            if (/^(是|否|查看)$/.test(ct)) continue;
            if (/^[A-Za-z0-9\-_]{8,}$/.test(ct)) continue;
            if (/学年/.test(ct) && /学期/.test(ct)) continue;
            cname = ct;
            break;
          }
        }
        if (!cname) continue;
        seenLinks[targetUrl] = true;
        detailLinks.push({
          name: cname,
          url: targetUrl,
          semester: (semCol >= 0 && semCol < cellTexts.length) ? cellTexts[semCol] : '',
          teacher: (teacherCol >= 0 && teacherCol < cellTexts.length) ? cellTexts[teacherCol] : ''
        });
      }
    }
  }
  var pageText = '';
  try {
    pageText = (document.body && document.body.innerText) ? document.body.innerText.slice(0, 2000) : '';
  } catch (e) {}
  return JSON.stringify({ url: location.href, title: document.title, tables: tables, cards: cards, detailLinks: detailLinks, pageText: pageText });
})();
''';

  /// Parses Chinese/numeric week expressions such as:
  /// "1-16周", "1-15周(单)", "2-16周(双)", "第1-8,10-12周", "1,3,5周".
  static List<int> parseWeeks(String raw, {int defaultTotalWeeks = 16}) {
    final text = raw.replaceAll('～', '-').replaceAll('~', '-').replaceAll('至', '-');
    final weeks = <int>{};
    final pattern = RegExp(
      r'(\d{1,2})\s*-\s*(\d{1,2})(?:\s*周)?(?:\s*[\(（\[\|｜\/]?\s*([单双])\s*周?[\)）\]\}】]?)?|(?<![\d-])(\d{1,2})(?=\s*(?:周|,|，|、|$))',
    );
    for (final m in pattern.allMatches(text)) {
      if (m.group(1) != null && m.group(2) != null) {
        final start = int.parse(m.group(1)!);
        final end = int.parse(m.group(2)!);
        if (start < 1 || end < start || end > 30) continue;
        final parity = m.group(3);
        for (var w = start; w <= end; w++) {
          if (parity == '单' && w.isEven) continue;
          if (parity == '双' && w.isOdd) continue;
          weeks.add(w);
        }
      } else if (m.group(4) != null) {
        final w = int.parse(m.group(4)!);
        if (w >= 1 && w <= 30) weeks.add(w);
      }
    }
    if (weeks.isEmpty) {
      return List<int>.generate(defaultTotalWeeks, (i) => i + 1);
    }
    final list = weeks.toList()..sort();
    return list;
  }

  static int? parseWeekday(String text) {
    final s = text.replaceAll(RegExp(r'\s+'), '');
    if (RegExp(r'(星期|周|礼拜)一|Mon', caseSensitive: false).hasMatch(s)) return 1;
    if (RegExp(r'(星期|周|礼拜)二|Tue', caseSensitive: false).hasMatch(s)) return 2;
    if (RegExp(r'(星期|周|礼拜)三|Wed', caseSensitive: false).hasMatch(s)) return 3;
    if (RegExp(r'(星期|周|礼拜)四|Thu', caseSensitive: false).hasMatch(s)) return 4;
    if (RegExp(r'(星期|周|礼拜)五|Fri', caseSensitive: false).hasMatch(s)) return 5;
    if (RegExp(r'(星期|周|礼拜)六|Sat', caseSensitive: false).hasMatch(s)) return 6;
    if (RegExp(r'(星期|周|礼拜)[日天]|Sun', caseSensitive: false).hasMatch(s)) return 7;
    return null;
  }

  static ({int start, int end})? parseSections(String text) {
    final normalized = text.replaceAll('～', '-').replaceAll('~', '-');
    final mList =
        RegExp(r'第?\s*(\d{1,2}(?:\s*[,、]\s*\d{1,2})+)\s*节').firstMatch(normalized);
    if (mList != null) {
      final nums = RegExp(r'\d{1,2}')
          .allMatches(mList.group(1)!)
          .map((m) => int.parse(m.group(0)!))
          .toList();
      if (nums.isNotEmpty) {
        final a = nums.first.clamp(1, 16);
        final b = nums.last.clamp(a, 16);
        return (start: a, end: b);
      }
    }
    final m1 = RegExp(r'第?\s*(\d{1,2})\s*[-,、]\s*(\d{1,2})\s*节').firstMatch(normalized);
    if (m1 != null) {
      final a = int.parse(m1.group(1)!).clamp(1, 16);
      final b = int.parse(m1.group(2)!).clamp(a, 16);
      return (start: a, end: b);
    }
    final m2 = RegExp(r'第\s*(\d{1,2})\s*节').firstMatch(normalized);
    if (m2 != null) {
      final a = int.parse(m2.group(1)!).clamp(1, 16);
      return (start: a, end: a);
    }
    return null;
  }

  /// Parses the JSON payload returned by [webViewExtractTablesJs].
  /// Supports:
  /// 1) Weekly grid tables (UCAS SEP, Zhengfang, Qiangzhi, Shuwei, etc.)
  /// 2) Enrolled-course list tables (UCAS SEP course selection table)
  static List<CourseItem> parseWebViewPayload(
    String rawPayload, {
    int defaultTotalWeeks = 16,
  }) {
    dynamic decoded;
    try {
      decoded = jsonDecode(rawPayload);
      if (decoded is String) decoded = jsonDecode(decoded);
    } catch (_) {
      return const [];
    }
    if (decoded is! Map) return const [];
    final tables = decoded['tables'];
    if (tables is! List) return const [];

    final now = DateTime.now().toUtc();
    final results = <CourseItem>[];
    final dedup = <String>{};

    void addUnique(CourseItem c) {
      final key =
          '${c.name}|${c.weekday}|${c.startSection}|${c.endSection}|${c.weeks.join(",")}';
      if (dedup.add(key)) results.add(c);
    }

    for (final rawTable in tables) {
      if (rawTable is! Map) continue;
      final rows = rawTable['rows'];
      if (rows is! List || rows.length < 2) continue;

      // Strategy A: Grid timetable (header contains 星期一..星期日 / 周一..周日)
      final gridParsed = _tryParseGridTable(rows, now, defaultTotalWeeks);
      for (final c in gridParsed) {
        addUnique(c);
      }

      // Strategy B: List table (columns like 课程名称 / 上课时间 / 上课地点 / 教师)
      if (gridParsed.isEmpty) {
        final listParsed = _tryParseListTable(rows, now, defaultTotalWeeks);
        for (final c in listParsed) {
          addUnique(c);
        }
      }
    }

    // Strategy C: Non-table card blocks fallback (mobile/modern portal views)
    if (results.isEmpty) {
      final rawCards = decoded['cards'];
      if (rawCards is List) {
        final cardParsed = _tryParseCardBlocks(rawCards, now, defaultTotalWeeks);
        for (final c in cardParsed) {
          addUnique(c);
        }
      }
    }

    // Strategy D: Single key-value detail page fallback (e.g. UCAS 课程时间地点信息)
    if (results.isEmpty) {
      final pageText = (decoded['pageText'] as String? ?? '').trim();
      final nameMatch =
          RegExp(r'课程名称[:：]\s*([^\r\n]+)').firstMatch(pageText);
      final semMatch =
          RegExp(r'\d{4}[—–-]\d{4}学年[^\r\n:：]*').firstMatch(pageText);
      final fallbackName = nameMatch?.group(1)?.trim() ?? '';
      final fallbackSem = semMatch?.group(0)?.trim() ?? '';
      for (final rawTable in tables) {
        if (rawTable is! Map) continue;
        final rows = rawTable['rows'];
        if (rows is! List || rows.isEmpty) continue;
        final pairs = <({String label, String value})>[];
        for (final row in rows) {
          if (row is! List || row.length < 2) continue;
          final c0 = row[0];
          final c1 = row[1];
          if (c0 is! Map || c1 is! Map) continue;
          final label = (c0['text'] as String? ?? '').trim();
          final value = (c1['text'] as String? ?? '').trim();
          if (label.isNotEmpty) pairs.add((label: label, value: value));
        }
        final hasTime = pairs.any((p) => p.label.contains('上课时间'));
        if (!hasTime) continue;
        final parsed = _parseDetailPairs(
          name: fallbackName.isNotEmpty ? fallbackName : '未命名课程',
          semester: fallbackSem,
          teacher: '',
          pairs: pairs,
          now: now,
          defaultTotalWeeks: defaultTotalWeeks,
        );
        for (final c in parsed) {
          addUnique(c);
        }
      }
    }

    results.sort((a, b) {
      final w = a.weekday.compareTo(b.weekday);
      return w != 0 ? w : a.startSection.compareTo(b.startSection);
    });
    return results;
  }

  /// Extracts linked course detail URLs (e.g. UCAS `已选课程` rows with `查看` links).
  static List<LinkedCourseLink> extractDetailLinks(String rawPayload) {
    dynamic decoded;
    try {
      decoded = jsonDecode(rawPayload);
      if (decoded is String) decoded = jsonDecode(decoded);
    } catch (_) {
      return const [];
    }
    if (decoded is! Map) return const [];
    final rawLinks = decoded['detailLinks'];
    if (rawLinks is! List) return const [];
    final out = <LinkedCourseLink>[];
    final seen = <String>{};
    for (final item in rawLinks) {
      if (item is! Map) continue;
      final url = (item['url'] as String? ?? '').trim();
      final name = (item['name'] as String? ?? '').trim();
      if (url.isEmpty || name.isEmpty || !seen.add(url)) continue;
      out.add(
        LinkedCourseLink(
          name: name,
          url: url,
          semester: (item['semester'] as String? ?? '').trim(),
          teacher: (item['teacher'] as String? ?? '').trim(),
        ),
      );
    }
    return out;
  }

  /// Builds an async JS script that fetches all [links] with session cookies,
  /// extracts key-value detail tables, and posts the JSON back via the
  /// `OnScheduleExtract` JavaScriptChannel.
  static String buildFetchLinkedDetailsJs(
    String reqId,
    List<LinkedCourseLink> links,
  ) {
    final encodedLinks = jsonEncode(links.map((e) => e.toJson()).toList());
    final encodedReqId = jsonEncode(reqId);
    return '''
(async function() {
  var reqId = $encodedReqId;
  var links = $encodedLinks;
  var details = [];
  function parseDoc(html, item) {
    var parser = new DOMParser();
    var doc = parser.parseFromString(html, 'text/html');
    var bodyText = (doc.body && doc.body.innerText) ? doc.body.innerText : '';
    var nm = bodyText.match(/课程名称[:：]\\s*([^\\r\\n]+)/);
    var sm = bodyText.match(/\\d{4}[—–-]\\d{4}学年[^\\r\\n:：]*/);
    var pairs = [];
    var trs = Array.from(doc.querySelectorAll('tr'));
    for (var i = 0; i < trs.length; i++) {
      var cells = Array.from(trs[i].children).filter(function(el) {
        return el.tagName === 'TD' || el.tagName === 'TH';
      });
      if (cells.length >= 2) {
        var label = (cells[0].textContent || '').replace(/\\s+/g, ' ').trim();
        var value = (cells[1].textContent || '').replace(/\\s+/g, ' ').trim();
        if (label) pairs.push({ label: label, value: value });
      }
    }
    return {
      name: (nm && nm[1]) ? nm[1].trim() : item.name,
      semester: item.semester || ((sm && sm[0]) ? sm[0].trim() : ''),
      teacher: item.teacher || '',
      pairs: pairs
    };
  }
  try {
    var batchSize = 4;
    for (var i = 0; i < links.length; i += batchSize) {
      var batch = links.slice(i, i + batchSize);
      var res = await Promise.all(batch.map(async function(item) {
        try {
          var resp = await fetch(item.url, { credentials: 'include' });
          if (!resp.ok) return null;
          var html = await resp.text();
          return parseDoc(html, item);
        } catch (e) {
          return null;
        }
      }));
      for (var j = 0; j < res.length; j++) {
        if (res[j]) details.push(res[j]);
      }
    }
  } finally {
    if (window.OnScheduleExtract && window.OnScheduleExtract.postMessage) {
      window.OnScheduleExtract.postMessage(JSON.stringify({ reqId: reqId, details: details }));
    }
  }
})();
''';
  }

  /// Parses detail payloads returned by [buildFetchLinkedDetailsJs].
  static List<CourseItem> parseLinkedCourseDetails(
    String rawJson, {
    int defaultTotalWeeks = 20,
  }) {
    dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
      if (decoded is String) decoded = jsonDecode(decoded);
    } catch (_) {
      return const [];
    }
    final list = decoded is Map
        ? decoded['details']
        : (decoded is List ? decoded : null);
    if (list is! List) return const [];

    final now = DateTime.now().toUtc();
    final results = <CourseItem>[];
    final dedup = <String>{};

    for (final entry in list) {
      if (entry is! Map) continue;
      final name = (entry['name'] as String? ?? '').trim();
      final semester = (entry['semester'] as String? ?? '').trim();
      final teacher = (entry['teacher'] as String? ?? '').trim();
      final rawPairs = entry['pairs'];
      if (name.isEmpty || rawPairs is! List) continue;
      final pairs = <({String label, String value})>[];
      for (final p in rawPairs) {
        if (p is! Map) continue;
        final label = (p['label'] as String? ?? '').trim();
        final value = (p['value'] as String? ?? '').trim();
        if (label.isNotEmpty) pairs.add((label: label, value: value));
      }
      final parsed = _parseDetailPairs(
        name: name,
        semester: semester,
        teacher: teacher,
        pairs: pairs,
        now: now,
        defaultTotalWeeks: defaultTotalWeeks,
      );
      for (final c in parsed) {
        final key =
            '${c.name}|${c.weekday}|${c.startSection}|${c.endSection}|${c.weeks.join(",")}|${c.location}';
        if (dedup.add(key)) results.add(c);
      }
    }

    results.sort((a, b) {
      final w = a.weekday.compareTo(b.weekday);
      return w != 0 ? w : a.startSection.compareTo(b.startSection);
    });
    return results;
  }

  static List<CourseItem> _parseDetailPairs({
    required String name,
    required String semester,
    required String teacher,
    required List<({String label, String value})> pairs,
    required DateTime now,
    required int defaultTotalWeeks,
  }) {
    final cleanName = _cleanCourseName(name);
    if (cleanName.isEmpty) return const [];
    final out = <CourseItem>[];

    String curTime = '';
    String curLocation = '';
    String curWeeks = '';
    String curTeacher = teacher;

    void flush() {
      if (curTime.isEmpty) return;
      final wd = parseWeekday(curTime);
      final sec = parseSections(curTime);
      if (wd != null && sec != null) {
        final weeks = curWeeks.isNotEmpty
            ? parseWeeks(curWeeks, defaultTotalWeeks: defaultTotalWeeks)
            : List<int>.generate(defaultTotalWeeks, (i) => i + 1);
        out.add(
          CourseItem(
            id: _uuid.v4(),
            name: cleanName,
            teacher: curTeacher,
            location: curLocation,
            weekday: wd,
            startSection: sec.start,
            endSection: sec.end,
            weeks: weeks,
            colorValue: CourseItem.colorForName(cleanName),
            notes: semester,
            updatedAt: now,
          ),
        );
      }
      curTime = '';
      curLocation = '';
      curWeeks = '';
      curTeacher = teacher;
    }

    for (final pair in pairs) {
      final label = pair.label.replaceAll(RegExp(r'\s+'), '');
      final value = pair.value.trim();
      if (label.contains('上课时间') || label == '时间') {
        if (curTime.isNotEmpty) flush();
        curTime = value;
      } else if (label.contains('上课地点') ||
          label.contains('地点') ||
          label.contains('教室')) {
        curLocation = value;
      } else if (label.contains('上课周次') || label.contains('周次')) {
        curWeeks = value;
      } else if (label.contains('教师') || label.contains('老师')) {
        if (value.isNotEmpty) curTeacher = value;
      }
    }
    flush();
    return out;
  }

  static List<CourseItem> _tryParseCardBlocks(
    List<dynamic> cards,
    DateTime now,
    int defaultTotalWeeks,
  ) {
    final out = <CourseItem>[];
    for (final raw in cards) {
      if (raw is! String) continue;
      final lines = raw
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      if (lines.length < 2) continue;
      final joined = lines.join(' ');
      final wd = parseWeekday(joined);
      final sec = parseSections(joined);
      if (wd == null || sec == null) continue;
      final name = _cleanCourseName(lines.first);
      if (name.isEmpty) continue;
      final weeks = RegExp(r'\d+\s*[-~～至,，]?\s*\d*\s*周').hasMatch(joined)
          ? parseWeeks(joined, defaultTotalWeeks: defaultTotalWeeks)
          : List<int>.generate(defaultTotalWeeks, (i) => i + 1);
      var location = '';
      var teacher = '';
      for (final line in lines.skip(1)) {
        if (location.isEmpty &&
            RegExp(r'(教[一二三四五六七八九十\d]|教学楼|主楼|理教|公教|逸夫|综合|实验|机房|操场|体育|楼|室|馆|厅|座|校区|学园|雁栖湖|玉泉|中关村|[A-Za-z]-?\d{3}|\b\d{3,4}\b)')
                .hasMatch(line)) {
          location = line
              .replaceAll(RegExp(r'^地点[:：]?\s*|^教室[:：]?\s*'), '')
              .trim();
        } else if (teacher.isEmpty &&
            !RegExp(r'第?\d+[-~]\d+节|\d+[-~]\d+周').hasMatch(line) &&
            parseWeekday(line) == null &&
            line.length <= 24) {
          teacher =
              line.replaceAll(RegExp(r'^教师[:：]?\s*|^老师[:：]?\s*'), '').trim();
        }
      }
      out.add(
        CourseItem(
          id: _uuid.v4(),
          name: name,
          teacher: teacher,
          location: location,
          weekday: wd,
          startSection: sec.start,
          endSection: sec.end,
          weeks: weeks,
          colorValue: CourseItem.colorForName(name),
          updatedAt: now,
        ),
      );
    }
    return out;
  }

  static List<CourseItem> _tryParseGridTable(
    List<dynamic> rows,
    DateTime now,
    int defaultTotalWeeks,
  ) {
    // Locate weekday header row
    int headerRowIdx = -1;
    final colToWeekday = <int, int>{};
    for (var r = 0; r < rows.length && r < 4; r++) {
      final cells = rows[r];
      if (cells is! List) continue;
      final map = <int, int>{};
      var col = 0;
      for (final cell in cells) {
        if (cell is! Map) continue;
        final text = (cell['text'] as String? ?? '').trim();
        final span = (cell['colSpan'] as num?)?.toInt() ?? 1;
        final wd = parseWeekday(text);
        if (wd != null) {
          map[col] = wd;
        }
        col += span;
      }
      if (map.length >= 5) {
        headerRowIdx = r;
        colToWeekday.addAll(map);
        break;
      }
    }
    if (headerRowIdx < 0) return const [];

    // Expand rowSpan / colSpan into a virtual 2D grid
    final occupied = <int, Set<int>>{};
    final parsed = <CourseItem>[];
    var currentSection = 0;

    for (var r = headerRowIdx + 1; r < rows.length; r++) {
      final cells = rows[r];
      if (cells is! List) continue;
      var col = 0;
      int? rowSection;

      for (final cell in cells) {
        if (cell is! Map) continue;
        while (occupied[r]?.contains(col) == true) {
          col++;
        }
        final text = (cell['text'] as String? ?? '').trim();
        final rowSpan = ((cell['rowSpan'] as num?)?.toInt() ?? 1).clamp(1, 12);
        final colSpan = ((cell['colSpan'] as num?)?.toInt() ?? 1).clamp(1, 7);

        for (var rr = r; rr < r + rowSpan; rr++) {
          for (var cc = col; cc < col + colSpan; cc++) {
            occupied.putIfAbsent(rr, () => <int>{}).add(cc);
          }
        }

        if (col < (colToWeekday.keys.reduce((a, b) => a < b ? a : b))) {
          final secMatch = RegExp(r'\b(\d{1,2})\b').firstMatch(text);
          if (secMatch != null) {
            final numVal = int.parse(secMatch.group(1)!);
            if (numVal >= 1 && numVal <= 14) rowSection = numVal;
          }
        } else {
          final wd = colToWeekday[col];
          if (wd != null && text.length >= 2) {
            final baseStart = rowSection ?? (currentSection + 1);
            final baseEnd = (baseStart + rowSpan - 1).clamp(baseStart, 14);
            parsed.addAll(
              _parseGridCellBlocks(
                text: text,
                weekday: wd,
                fallbackStart: baseStart,
                fallbackEnd: baseEnd,
                now: now,
                defaultTotalWeeks: defaultTotalWeeks,
              ),
            );
          }
        }
        col += colSpan;
      }
      currentSection = rowSection ?? (currentSection + 1);
    }

    return parsed;
  }

  static List<CourseItem> _parseGridCellBlocks({
    required String text,
    required int weekday,
    required int fallbackStart,
    required int fallbackEnd,
    required DateTime now,
    required int defaultTotalWeeks,
  }) {
    // Split multi-course cells separated by blank lines or dashed dividers
    final rawBlocks = text
        .split(RegExp(r'\n\s*\n|-{3,}'))
        .map((b) => b.trim())
        .where((b) => b.length >= 2)
        .toList();
    final out = <CourseItem>[];

    for (final block in rawBlocks) {
      final lines = block
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      if (lines.isEmpty) continue;

      final name = _cleanCourseName(lines.first);
      if (name.isEmpty) continue;

      final joined = lines.join(' ');
      final sec = parseSections(joined);
      final startSec = sec?.start ?? fallbackStart.clamp(1, 12);
      final endSec = sec?.end ?? fallbackEnd.clamp(startSec, 12);
      final weeks = RegExp(r'\d+\s*[-~～至,，]?\s*\d*\s*周').hasMatch(joined)
          ? parseWeeks(joined, defaultTotalWeeks: defaultTotalWeeks)
          : List<int>.generate(defaultTotalWeeks, (i) => i + 1);

      var location = '';
      var teacher = '';
      for (final line in lines.skip(1)) {
        if (location.isEmpty &&
            RegExp(r'(教[一二三四五六七八九十\d]|教学楼|主楼|理教|公教|逸夫|综合|实验|机房|操场|体育|楼|室|馆|厅|座|校区|学园|雁栖湖|玉泉|中关村|[A-Za-z]-?\d{3}|\b\d{3,4}\b)')
                .hasMatch(line)) {
          location = line
              .replaceAll(RegExp(r'^地点[:：]?\s*|^教室[:：]?\s*'), '')
              .trim();
        } else if (teacher.isEmpty &&
            !RegExp(r'第?\d+[-~]\d+节|\d+[-~]\d+周').hasMatch(line) &&
            line.length <= 24) {
          teacher = line.replaceAll(RegExp(r'^教师[:：]?\s*|^老师[:：]?\s*'), '').trim();
        }
      }

      out.add(
        CourseItem(
          id: _uuid.v4(),
          name: name,
          teacher: teacher,
          location: location,
          weekday: weekday,
          startSection: startSec,
          endSection: endSec,
          weeks: weeks,
          colorValue: CourseItem.colorForName(name),
          updatedAt: now,
        ),
      );
    }
    return out;
  }

  static List<CourseItem> _tryParseListTable(
    List<dynamic> rows,
    DateTime now,
    int defaultTotalWeeks,
  ) {
    final headerCells = rows.first;
    if (headerCells is! List) return const [];
    final headers = headerCells
        .whereType<Map>()
        .map((c) => (c['text'] as String? ?? '').replaceAll(RegExp(r'\s+'), ''))
        .toList();

    final nameIdx = headers.indexWhere((h) => h.contains('课程名') || h == '课程');
    final timeIdx = headers.indexWhere(
      (h) => h.contains('上课时间') || h.contains('时间') || h.contains('节次'),
    );
    if (nameIdx < 0 || timeIdx < 0) return const [];
    final locIdx = headers.indexWhere((h) => h.contains('地点') || h.contains('教室'));
    final teacherIdx = headers.indexWhere((h) => h.contains('教师') || h.contains('老师'));
    final weekIdx = headers.indexWhere((h) => h.contains('周次') || h.contains('上课周'));

    final out = <CourseItem>[];
    for (final row in rows.skip(1)) {
      if (row is! List) continue;
      final texts = row
          .whereType<Map>()
          .map((c) => (c['text'] as String? ?? '').trim())
          .toList();
      if (nameIdx >= texts.length || timeIdx >= texts.length) continue;

      final name = _cleanCourseName(texts[nameIdx]);
      if (name.isEmpty) continue;
      final timeText = texts[timeIdx];
      final locText =
          (locIdx >= 0 && locIdx < texts.length) ? texts[locIdx] : '';
      final teacherText =
          (teacherIdx >= 0 && teacherIdx < texts.length) ? texts[teacherIdx] : '';
      final weekText =
          (weekIdx >= 0 && weekIdx < texts.length) ? texts[weekIdx] : timeText;

      final segments = timeText.split(RegExp(r'[\n;；]+'));
      for (final seg in segments) {
        final wd = parseWeekday(seg);
        final sec = parseSections(seg);
        if (wd == null || sec == null) continue;
        final weeks = parseWeeks(
          '$weekText $seg',
          defaultTotalWeeks: defaultTotalWeeks,
        );
        out.add(
          CourseItem(
            id: _uuid.v4(),
            name: name,
            teacher: teacherText,
            location: locText,
            weekday: wd,
            startSection: sec.start,
            endSection: sec.end,
            weeks: weeks,
            colorValue: CourseItem.colorForName(name),
            updatedAt: now,
          ),
        );
      }
    }
    return out;
  }

  static String _cleanCourseName(String raw) {
    var s = raw
        .replaceAll(RegExp(r'[\(（]?\d+[-~～]\d+周[\)）]?'), '')
        .replaceAll(RegExp(r'第?\d+[-~～]\d+节'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (s.length > 36) s = s.substring(0, 36).trim();
    return s;
  }

  /// Parses an iCalendar (.ics) file into [CourseItem] entries mapped onto
  /// [settings]'s semester weeks and section times.
  static List<CourseItem> parseIcs(
    String content,
    CourseTableSettings settings,
  ) {
    // Unfold RFC 5545 folded lines
    final unfolded = content.replaceAll(RegExp(r'\r?\n[ \t]'), '');
    final lines = unfolded.split(RegExp(r'\r?\n'));
    final now = DateTime.now().toUtc();

    final grouped = <String, ({
      String name,
      String location,
      int weekday,
      int startSection,
      int endSection,
      Set<int> weeks,
    })>{};

    bool inEvent = false;
    String summary = '';
    String location = '';
    DateTime? dtStart;
    DateTime? dtEnd;

    DateTime? parseIcsTime(String val) {
      final cleaned = val.trim();
      final m = RegExp(
        r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z)?$',
      ).firstMatch(cleaned);
      if (m == null) return null;
      final dt = m.group(7) == 'Z'
          ? DateTime.utc(
              int.parse(m.group(1)!),
              int.parse(m.group(2)!),
              int.parse(m.group(3)!),
              int.parse(m.group(4)!),
              int.parse(m.group(5)!),
            ).toLocal()
          : DateTime(
              int.parse(m.group(1)!),
              int.parse(m.group(2)!),
              int.parse(m.group(3)!),
              int.parse(m.group(4)!),
              int.parse(m.group(5)!),
            );
      return dt;
    }

    int nearestSection(int minutes, {required bool isEnd}) {
      var bestSec = 1;
      var bestDiff = 1 << 30;
      for (final s in settings.sections) {
        final target = isEnd
            ? (s.endHour * 60 + s.endMinute)
            : (s.startHour * 60 + s.startMinute);
        final diff = (minutes - target).abs();
        if (diff < bestDiff) {
          bestDiff = diff;
          bestSec = s.section;
        }
      }
      return bestSec;
    }

    for (final line in lines) {
      if (line == 'BEGIN:VEVENT') {
        inEvent = true;
        summary = '';
        location = '';
        dtStart = null;
        dtEnd = null;
      } else if (line == 'END:VEVENT' && inEvent) {
        inEvent = false;
        if (summary.isNotEmpty && dtStart != null) {
          final week = settings.weekNumberForDate(dtStart);
          final resolvedWeek =
              (week >= 1 && week <= settings.totalWeeks) ? week : 1;
          final startMin = dtStart.hour * 60 + dtStart.minute;
          final endDt = dtEnd ?? dtStart.add(const Duration(minutes: 90));
          final endMin = endDt.hour * 60 + endDt.minute;
          final startSec = nearestSection(startMin, isEnd: false);
          final endSec = nearestSection(endMin, isEnd: true).clamp(startSec, 12);
          final key = '$summary|$location|${dtStart.weekday}|$startSec|$endSec';
          final existing = grouped[key];
          if (existing == null) {
            grouped[key] = (
              name: summary,
              location: location,
              weekday: dtStart.weekday,
              startSection: startSec,
              endSection: endSec,
              weeks: {resolvedWeek},
            );
          } else {
            existing.weeks.add(resolvedWeek);
          }
        }
      } else if (inEvent) {
        final idx = line.indexOf(':');
        if (idx <= 0) continue;
        final keyPart = line.substring(0, idx).split(';').first.toUpperCase();
        final value = line
            .substring(idx + 1)
            .replaceAll(r'\n', ' ')
            .replaceAll(r'\,', ',')
            .replaceAll(r'\;', ';')
            .trim();
        if (keyPart == 'SUMMARY') summary = _cleanCourseName(value);
        if (keyPart == 'LOCATION') location = value;
        if (keyPart == 'DTSTART') dtStart = parseIcsTime(value);
        if (keyPart == 'DTEND') dtEnd = parseIcsTime(value);
      }
    }

    return grouped.values.map((g) {
      final weeks = g.weeks.toList()..sort();
      return CourseItem(
        id: _uuid.v4(),
        name: g.name,
        location: g.location,
        weekday: g.weekday,
        startSection: g.startSection,
        endSection: g.endSection,
        weeks: weeks,
        colorValue: CourseItem.colorForName(g.name),
        updatedAt: now,
      );
    }).toList();
  }
}
