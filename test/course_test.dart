import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/data/course_semester_store.dart';
import 'package:onschedule/data/school_portals.dart';
import 'package:onschedule/models/course_item.dart';
import 'package:onschedule/services/course_file_importer.dart';
import 'package:onschedule/services/course_parser.dart';
import 'package:onschedule/services/sync_service.dart';
import 'package:onschedule/widgets/school_picker_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('CourseParser.parseWeeks handles ranges, odd/even, and comma lists', () {
    expect(CourseParser.parseWeeks('1-4周'), [1, 2, 3, 4]);
    expect(CourseParser.parseWeeks('1-6周(单)'), [1, 3, 5]);
    expect(CourseParser.parseWeeks('2-6周(双)'), [2, 4, 6]);
    expect(CourseParser.parseWeeks('1,3,5-7周'), [1, 3, 5, 6, 7]);
  });

  test('CourseParser.parseWebViewPayload parses weekly grid tables', () {
    final payload = jsonEncode({
      'url': 'https://xkgo.ucas.ac.cn:3000/courseManage/main',
      'tables': [
        {
          'rows': [
            [
              {'text': '节次', 'colSpan': 1, 'rowSpan': 1},
              {'text': '星期一', 'colSpan': 1, 'rowSpan': 1},
              {'text': '星期二', 'colSpan': 1, 'rowSpan': 1},
              {'text': '星期三', 'colSpan': 1, 'rowSpan': 1},
              {'text': '星期四', 'colSpan': 1, 'rowSpan': 1},
              {'text': '星期五', 'colSpan': 1, 'rowSpan': 1},
            ],
            [
              {'text': '1', 'colSpan': 1, 'rowSpan': 1},
              {
                'text': '高等元素地球化学\n1-16周\n教一-107\n李秋立',
                'colSpan': 1,
                'rowSpan': 2,
              },
              {'text': '', 'colSpan': 1, 'rowSpan': 1},
              {'text': '', 'colSpan': 1, 'rowSpan': 1},
              {'text': '', 'colSpan': 1, 'rowSpan': 1},
              {'text': '', 'colSpan': 1, 'rowSpan': 1},
            ],
            [
              {'text': '2', 'colSpan': 1, 'rowSpan': 1},
              {'text': '', 'colSpan': 1, 'rowSpan': 1},
              {'text': '', 'colSpan': 1, 'rowSpan': 1},
              {'text': '', 'colSpan': 1, 'rowSpan': 1},
              {'text': '', 'colSpan': 1, 'rowSpan': 1},
            ],
          ],
        }
      ],
    });

    final courses = CourseParser.parseWebViewPayload(payload);
    expect(courses.length, 1);
    expect(courses.first.name, '高等元素地球化学');
    expect(courses.first.weekday, 1);
    expect(courses.first.startSection, 1);
    expect(courses.first.endSection, 2);
    expect(courses.first.location, '教一-107');
    expect(courses.first.teacher, '李秋立');
    expect(courses.first.weeks.length, 16);
  });

  test('CourseParser.parseIcs maps VEVENT entries onto sections and weeks', () {
    final settings = CourseTableSettings(
      semesterStart: DateTime(2026, 9, 7), // Monday of week 1
      updatedAt: DateTime.utc(2026, 9, 1),
    );
    const ics = '''
BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VEVENT
DTSTART:20260907T083000
DTEND:20260907T101000
SUMMARY:行星科学导论
LOCATION:教二-201
END:VEVENT
BEGIN:VEVENT
DTSTART:20260914T083000
DTEND:20260914T101000
SUMMARY:行星科学导论
LOCATION:教二-201
END:VEVENT
END:VCALENDAR
''';
    final parsed = CourseParser.parseIcs(ics, settings);
    expect(parsed.length, 1);
    expect(parsed.first.name, '行星科学导论');
    expect(parsed.first.weekday, 1);
    expect(parsed.first.startSection, 1);
    expect(parsed.first.endSection, 2);
    expect(parsed.first.weeks, [1, 2]);
  });

  test('CourseTableSettings computes week number and coursesForDate', () {
    final settings = CourseTableSettings(
      semesterStart: DateTime(2026, 9, 7),
      updatedAt: DateTime.utc(2026, 9, 1),
    );
    final c = CourseItem(
      id: 'c1',
      name: '同位素地球化学',
      weekday: 2,
      startSection: 3,
      endSection: 4,
      weeks: [1, 3, 5],
      updatedAt: DateTime.utc(2026, 9, 1),
    );
    expect(settings.weekNumberForDate(DateTime(2026, 9, 8)), 1);
    expect(settings.coursesForDate(DateTime(2026, 9, 8), [c]).length, 1);
    expect(settings.coursesForDate(DateTime(2026, 9, 15), [c]), isEmpty);
  });

  test('CourseParser handles extra multi-university week and section formats', () {
    expect(
      CourseParser.parseWeeks('{第1-6周|单周}'),
      [1, 3, 5],
    );
    expect(
      CourseParser.parseWeeks('2-6(双)'),
      [2, 4, 6],
    );
    expect(
      CourseParser.parseSections('第1,2,3节'),
      (start: 1, end: 3),
    );
    expect(
      CourseParser.parseSections('(01-02节)'),
      (start: 1, end: 2),
    );
  });

  test('SchoolPortalRegistry builtIn list has unique IDs and valid URLs', () {
    final builtIn = SchoolPortalRegistry.builtIn;
    expect(builtIn.length, greaterThanOrEqualTo(50));

    final ids = <String>{};
    for (final s in builtIn) {
      expect(ids.add(s.id), isTrue, reason: 'Duplicate school id: ${s.id}');
      expect(s.name, isNotEmpty);
      final uri = Uri.tryParse(s.url);
      expect(uri, isNotNull, reason: 'Invalid URL for ${s.name}: ${s.url}');
      expect(
        uri!.scheme == 'http' || uri.scheme == 'https',
        isTrue,
        reason: 'Unsupported scheme for ${s.name}: ${s.url}',
      );
      expect(uri.host, isNotEmpty, reason: 'Missing host for ${s.name}');
    }

    expect(ids.contains('ucas'), isTrue);
    expect(ids.contains('pku'), isTrue);
    expect(ids.contains('thu'), isTrue);
    expect(ids.contains('zju'), isTrue);
  });

  test('SchoolPortalRegistry filter matches name, alias, region, and case', () {
    final builtIn = SchoolPortalRegistry.builtIn;

    expect(
      SchoolPortalRegistry.filter(builtIn, '国科大').first.id,
      'ucas',
    );
    expect(
      SchoolPortalRegistry.filter(builtIn, 'ZJU').first.id,
      'zju',
    );
    expect(
      SchoolPortalRegistry.filter(builtIn, '北京大学').first.id,
      'pku',
    );
    expect(
      SchoolPortalRegistry.filter(builtIn, '北京').length,
      greaterThanOrEqualTo(10),
    );
  });

  test('SchoolPortal serialization and URL helpers work as expected', () {
    const portal = SchoolPortal(
      id: 'custom_1',
      name: '测试大学',
      url: 'https://jwxt.test.edu.cn/',
      aliases: ['测大', 'test'],
      region: '自定义',
      systemHint: '正方教务',
      tip: '登录后打开课表页',
      isCustom: true,
    );
    final roundTrip = SchoolPortal.fromJson(portal.toJson());
    expect(roundTrip.id, portal.id);
    expect(roundTrip.name, portal.name);
    expect(roundTrip.url, portal.url);
    expect(roundTrip.aliases, portal.aliases);
    expect(roundTrip.region, portal.region);
    expect(roundTrip.systemHint, portal.systemHint);
    expect(roundTrip.tip, portal.tip);
    expect(roundTrip.isCustom, isTrue);
    expect(roundTrip.hostLabel, 'jwxt.test.edu.cn');

    expect(
      SchoolPortalRegistry.normalizeUrl('jwxt.example.edu.cn'),
      'https://jwxt.example.edu.cn',
    );
    expect(
      SchoolPortalRegistry.normalizeUrl('http://jwxt.example.edu.cn'),
      'http://jwxt.example.edu.cn',
    );
    expect(
      SchoolPortalRegistry.normalizeUrl('   '),
      '',
    );
    expect(
      SchoolPortalRegistry.searchPortalUrl('复旦大学'),
      contains('cn.bing.com/search?q='),
    );
  });

  test('SchoolPortalRegistry persists last and custom schools', () async {
    SharedPreferences.setMockInitialValues({});

    expect(await SchoolPortalRegistry.loadLastSchool(), isNull);
    expect(await SchoolPortalRegistry.loadCustomSchools(), isEmpty);

    const last = SchoolPortal(
      id: 'thu',
      name: '清华大学',
      url: 'https://zhjw.cic.tsinghua.edu.cn/',
    );
    await SchoolPortalRegistry.saveLastSchool(last);
    final loadedLast = await SchoolPortalRegistry.loadLastSchool();
    expect(loadedLast?.id, 'thu');
    expect(loadedLast?.name, '清华大学');

    const custom = SchoolPortal(
      id: 'custom_abc',
      name: '示例学院',
      url: 'jwxt.sample.edu.cn',
    );
    final afterAdd = await SchoolPortalRegistry.addCustomSchool(custom);
    expect(afterAdd.length, 1);
    expect(afterAdd.first.url, 'https://jwxt.sample.edu.cn');
    expect(afterAdd.first.isCustom, isTrue);

    final afterRemove = await SchoolPortalRegistry.removeCustomSchool('custom_abc');
    expect(afterRemove, isEmpty);
  });

  testWidgets('SchoolPickerScreen lists, filters, and shows online search fallback',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(home: SchoolPickerScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('中国科学院大学'), findsOneWidget);
    expect(find.text('北京大学'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '清华');
    await tester.pumpAndSettle();
    expect(find.text('清华大学'), findsOneWidget);
    expect(find.text('北京大学'), findsNothing);

    await tester.enterText(find.byType(TextField), '某某神秘学院');
    await tester.pumpAndSettle();
    expect(find.textContaining('联网搜索「某某神秘学院'), findsOneWidget);
  });

  test('CourseSchedulePreset presets are valid and monotonic', () {
    expect(CourseSchedulePreset.presets.length, 4);
    for (final p in CourseSchedulePreset.presets) {
      expect(p.sections.length, 12);
      var prevEnd = -1;
      for (var i = 0; i < p.sections.length; i++) {
        final s = p.sections[i];
        expect(s.section, i + 1);
        final start = s.startHour * 60 + s.startMinute;
        final end = s.endHour * 60 + s.endMinute;
        expect(end, greaterThan(start));
        expect(start, greaterThanOrEqualTo(prevEnd));
        prevEnd = end;
      }
    }
  });

  test('CourseDayOverride handles holidays and makeup class mapping', () {
    final settings = CourseTableSettings(
      semesterStart: DateTime(2026, 9, 7), // Mon week 1
      semesterName: '2026 秋季',
      dayOverrides: {
        '2026-09-08': const CourseDayOverride(date: '2026-09-08', note: '放假'),
        '2026-09-12': const CourseDayOverride(
          date: '2026-09-12',
          substituteWeekday: 3,
          substituteWeek: 1,
          note: '周六补周三',
        ),
      },
      updatedAt: DateTime.utc(2026, 9, 1),
    );
    final tue = CourseItem(
      id: 't1',
      name: '周二课程',
      weekday: 2,
      startSection: 1,
      endSection: 2,
      weeks: [1],
      updatedAt: DateTime.utc(2026, 9, 1),
    );
    final wed = CourseItem(
      id: 'w1',
      name: '周三课程',
      weekday: 3,
      startSection: 3,
      endSection: 4,
      weeks: [1],
      updatedAt: DateTime.utc(2026, 9, 1),
    );

    expect(settings.coursesForDate(DateTime(2026, 9, 8), [tue, wed]), isEmpty);
    final makeup = settings.coursesForDate(DateTime(2026, 9, 12), [tue, wed]);
    expect(makeup.length, 1);
    expect(makeup.first.name, '周三课程');

    final rt = CourseTableSettings.fromJson(settings.toJson());
    expect(rt.semesterName, '2026 秋季');
    expect(rt.dayOverrides['2026-09-08']?.isHoliday, isTrue);
    expect(rt.dayOverrides['2026-09-12']?.shortBadge, '补周三');
  });

  test('CourseSemesterStore saves, loads, and deletes archives', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await CourseSemesterStore.loadAll(), isEmpty);

    final archive = CourseSemesterArchive(
      id: 'sem_1',
      name: '2026 秋季学期',
      settings: CourseTableSettings(
        semesterStart: DateTime(2026, 9, 7),
        semesterName: '2026 秋季学期',
        updatedAt: DateTime.utc(2026, 9, 1),
      ),
      courses: [
        CourseItem(
          id: 'c1',
          name: '矿物学',
          weekday: 1,
          startSection: 1,
          endSection: 2,
          weeks: [1, 2, 3],
          updatedAt: DateTime.utc(2026, 9, 1),
        ),
      ],
      archivedAt: DateTime.utc(2026, 9, 1),
    );

    await CourseSemesterStore.saveArchive(archive);
    final loaded = await CourseSemesterStore.loadAll();
    expect(loaded.length, 1);
    expect(loaded.first.name, '2026 秋季学期');
    expect(loaded.first.courses.first.name, '矿物学');

    await CourseSemesterStore.deleteArchive('sem_1');
    expect(await CourseSemesterStore.loadAll(), isEmpty);
  });

  test('CourseFileImporter parses WakeUp 5-line schedule format', () {
    const content = '''
{"courseLen":45,"id":1,"name":"Test"}
[{"node":1,"startTime":"08:00","endTime":"08:45"},{"node":2,"startTime":"08:55","endTime":"09:40"}]
{"id":1,"maxWeek":18,"startDate":"2026-09-07","tableName":"2026秋"}
[{"id":1,"courseName":"构造地质学","color":"#2E8B7A","note":"带放大镜"},{"id":2,"courseName":"岩石学","color":"#52669E","note":""}]
[{"id":1,"day":1,"startNode":1,"step":2,"startWeek":1,"endWeek":6,"type":1,"room":"教一-101","teacher":"张三"},{"id":2,"day":3,"startNode":1,"step":2,"startWeek":1,"endWeek":6,"type":2,"room":"教二-202","teacher":"李四"}]
''';
    final res = CourseFileImporter.parseWakeUpSchedule(content);
    expect(res.tableName, '2026秋');
    expect(res.totalWeeks, 18);
    expect(res.sections?.length, 2);
    expect(res.sections?.first.startLabel, '08:00');
    expect(res.courses.length, 2);
    expect(res.courses.first.name, '构造地质学');
    expect(res.courses.first.weeks, [1, 3, 5]);
    expect(res.courses.last.name, '岩石学');
    expect(res.courses.last.weeks, [2, 4, 6]);
  });

  test('CourseFileImporter parses in-memory .xlsx timetable with merged cells',
      () {
    const sharedStringsXml = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <si><t>节次</t></si>
  <si><t>星期一</t></si>
  <si><t>星期二</t></si>
  <si><t>星期三</t></si>
  <si><t>星期四</t></si>
  <si><t>星期五</t></si>
  <si><t>地球物理学导论&#10;1-12周&#10;教三-301&#10;王五</t></si>
</sst>
''';
    const sheetXml = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>
    <row r="1">
      <c r="A1" t="s"><v>0</v></c>
      <c r="B1" t="s"><v>1</v></c>
      <c r="C1" t="s"><v>2</v></c>
      <c r="D1" t="s"><v>3</v></c>
      <c r="E1" t="s"><v>4</v></c>
      <c r="F1" t="s"><v>5</v></c>
    </row>
    <row r="2">
      <c r="A2"><v>1</v></c>
      <c r="B2" t="s"><v>6</v></c>
    </row>
    <row r="3">
      <c r="A3"><v>2</v></c>
    </row>
  </sheetData>
  <mergeCells count="1">
    <mergeCell ref="B2:B3"/>
  </mergeCells>
</worksheet>
''';
    final archive = Archive();
    final ssBytes = utf8.encode(sharedStringsXml);
    final shBytes = utf8.encode(sheetXml);
    archive.addFile(ArchiveFile('xl/sharedStrings.xml', ssBytes.length, ssBytes));
    archive.addFile(ArchiveFile('xl/worksheets/sheet1.xml', shBytes.length, shBytes));
    final zipBytes = ZipEncoder().encode(archive)!;

    final parsed = CourseFileImporter.parseXlsx(zipBytes);
    expect(parsed.length, 1);
    expect(parsed.first.name, '地球物理学导论');
    expect(parsed.first.weekday, 1);
    expect(parsed.first.startSection, 1);
    expect(parsed.first.endSection, 2);
    expect(parsed.first.location, '教三-301');
    expect(parsed.first.teacher, '王五');
    expect(parsed.first.weeks.length, 12);
  });

  test('CourseParser falls back to non-table card blocks', () {
    final payload = jsonEncode({
      'url': 'https://example.edu.cn/mobile/timetable',
      'tables': [],
      'cards': [
        '高等数学\n周四 第3-4节\n1-16周\n公教-205\n赵六',
      ],
    });
    final parsed = CourseParser.parseWebViewPayload(payload);
    expect(parsed.length, 1);
    expect(parsed.first.name, '高等数学');
    expect(parsed.first.weekday, 4);
    expect(parsed.first.startSection, 3);
    expect(parsed.first.endSection, 4);
    expect(parsed.first.location, '公教-205');
    expect(parsed.first.teacher, '赵六');
  });

  test('CourseSchedulePreset lookup, comparison, and school preset links work',
      () {
    final ucasPreset = CourseSchedulePreset.byId('ucas_830');
    final std800 = CourseSchedulePreset.byId('std_800_45');
    expect(ucasPreset, isNotNull);
    expect(std800, isNotNull);
    expect(CourseSchedulePreset.byId('missing'), isNull);
    expect(
      CourseSchedulePreset.sectionsEqual(
        ucasPreset!.sections,
        CourseSectionTime.defaultSections,
      ),
      isTrue,
    );
    expect(
      CourseSchedulePreset.sectionsEqual(
        ucasPreset.sections,
        std800!.sections,
      ),
      isFalse,
    );

    final byId = {for (final s in SchoolPortalRegistry.builtIn) s.id: s};
    expect(byId['ucas']?.recommendedSchedulePresetId, 'ucas_830');
    expect(byId['pku']?.recommendedSchedulePresetId, 'std_800_50');
    expect(byId['zju']?.recommendedSchedulePresetId, 'std_800_45');

    final rt = SchoolPortal.fromJson(byId['ucas']!.toJson());
    expect(rt.recommendedSchedulePresetId, 'ucas_830');
  });

  test('CourseSemesterStore merges archives keeping newer archivedAt', () async {
    SharedPreferences.setMockInitialValues({});
    final oldA = CourseSemesterArchive(
      id: 'a',
      name: '旧版 A',
      settings: CourseTableSettings.defaults(DateTime(2026, 9, 7)),
      courses: const [],
      archivedAt: DateTime.utc(2026, 9, 1),
    );
    final newA = CourseSemesterArchive(
      id: 'a',
      name: '新版 A',
      settings: CourseTableSettings.defaults(DateTime(2026, 9, 7)),
      courses: const [],
      archivedAt: DateTime.utc(2026, 9, 10),
    );
    final onlyB = CourseSemesterArchive(
      id: 'b',
      name: '仅本地 B',
      settings: CourseTableSettings.defaults(DateTime(2026, 3, 2)),
      courses: const [],
      archivedAt: DateTime.utc(2026, 3, 1),
    );
    final onlyC = CourseSemesterArchive(
      id: 'c',
      name: '仅远端 C',
      settings: CourseTableSettings.defaults(DateTime(2026, 12, 1)),
      courses: const [],
      archivedAt: DateTime.utc(2026, 12, 1),
    );

    final merged = CourseSemesterStore.mergeArchives(
      [oldA, onlyB],
      [newA, onlyC],
    );
    expect(merged.map((e) => e.id).toList(), ['c', 'a', 'b']);
    expect(merged.firstWhere((e) => e.id == 'a').name, '新版 A');

    await CourseSemesterStore.replaceAll(merged);
    final reloaded = await CourseSemesterStore.loadAll();
    expect(reloaded.length, 3);
    expect(reloaded.first.id, 'c');
  });

  test('SyncService.persistBoundedCompletedArchive caps size and counts overflow',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final ids = List<String>.generate(
      SyncService.maxCompletedArchiveIds + 15,
      (i) => 'task_$i',
    );
    final kept = await SyncService.persistBoundedCompletedArchive(prefs, ids);
    expect(kept.length, SyncService.maxCompletedArchiveIds);
    expect(kept.last, 'task_${SyncService.maxCompletedArchiveIds + 14}');
    expect(prefs.getInt(SyncService.completedArchiveOverflowKey), 15);
  });

  test('CourseParser extracts UCAS detail links and parses single/multi-slot details',
      () {
    final payload = jsonEncode({
      'url': 'https://jwxk.ucas.ac.cn/courseManage/selectedCourse',
      'tables': [],
      'detailLinks': [
        {
          'name': '学术道德与学术写作规范-分论2班',
          'url': 'https://jwxk.ucas.ac.cn/course/courseTime/12345',
          'semester': '2026-2027学年(秋)第一学期',
          'teacher': '',
        },
        {
          'name': '火成岩石学',
          'url': 'https://jwxk.ucas.ac.cn/course/courseTime/67890',
          'semester': '2026-2027学年(秋)第一学期',
          'teacher': '张三',
        },
      ],
    });
    final links = CourseParser.extractDetailLinks(payload);
    expect(links.length, 2);
    expect(links.first.name, '学术道德与学术写作规范-分论2班');
    expect(links.first.url, 'https://jwxk.ucas.ac.cn/course/courseTime/12345');

    final detailsJson = jsonEncode({
      'reqId': 'req_1',
      'details': [
        {
          'name': '学术道德与学术写作规范-分论2班',
          'semester': '2026-2027学年(秋)第一学期',
          'teacher': '',
          'pairs': [
            {'label': '上课时间', 'value': '星期六： 第5、6节。'},
            {'label': '上课地点', 'value': '教二楼104'},
            {'label': '上课周次', 'value': '8、9、10、11、12'},
          ],
        },
        {
          'name': '火成岩石学',
          'semester': '2026-2027学年(秋)第一学期',
          'teacher': '张三',
          'pairs': [
            {'label': '上课时间', 'value': '星期二： 第1、2节。'},
            {'label': '上课地点', 'value': '教一楼201'},
            {'label': '上课周次', 'value': '1-10'},
            {'label': '上课时间', 'value': '星期四： 第3、4节。'},
            {'label': '上课地点', 'value': '教一楼202'},
            {'label': '上课周次', 'value': '11-16'},
          ],
        },
      ],
    });
    final courses = CourseParser.parseLinkedCourseDetails(detailsJson);
    expect(courses.length, 3);

    final moral = courses.firstWhere((c) => c.name.contains('学术道德'));
    expect(moral.weekday, 6);
    expect(moral.startSection, 5);
    expect(moral.endSection, 6);
    expect(moral.location, '教二楼104');
    expect(moral.weeks, [8, 9, 10, 11, 12]);
    expect(moral.notes, '2026-2027学年(秋)第一学期');

    final igneous = courses.where((c) => c.name == '火成岩石学').toList();
    expect(igneous.length, 2);
    expect(igneous.first.weekday, 2);
    expect(igneous.first.weeks.length, 10);
    expect(igneous.last.weekday, 4);
    expect(igneous.last.location, '教一楼202');
  });

  test('CourseParser parses standalone UCAS detail page via Strategy D', () {
    final payload = jsonEncode({
      'url': 'https://jwxk.ucas.ac.cn/course/courseTime/12345',
      'pageText': '课程时间地点信息\n课程名称： 学术道德与学术写作规范-分论2班\n2026—2027学年(秋)第一学期：',
      'tables': [
        {
          'rows': [
            [
              {'text': '上课时间', 'colSpan': 1, 'rowSpan': 1},
              {'text': '星期六： 第5、6节。', 'colSpan': 1, 'rowSpan': 1},
            ],
            [
              {'text': '上课地点', 'colSpan': 1, 'rowSpan': 1},
              {'text': '教二楼104', 'colSpan': 1, 'rowSpan': 1},
            ],
            [
              {'text': '上课周次', 'colSpan': 1, 'rowSpan': 1},
              {'text': '8、9、10、11、12', 'colSpan': 1, 'rowSpan': 1},
            ],
          ],
        },
      ],
    });
    final parsed = CourseParser.parseWebViewPayload(payload);
    expect(parsed.length, 1);
    expect(parsed.first.name, '学术道德与学术写作规范-分论2班');
    expect(parsed.first.weekday, 6);
    expect(parsed.first.startSection, 5);
    expect(parsed.first.endSection, 6);
    expect(parsed.first.location, '教二楼104');
    expect(parsed.first.weeks, [8, 9, 10, 11, 12]);
  });
}
