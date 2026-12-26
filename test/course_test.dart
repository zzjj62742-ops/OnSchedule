import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/course_item.dart';
import 'package:onschedule/services/course_parser.dart';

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
}
