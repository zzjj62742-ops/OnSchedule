import 'package:flutter/material.dart';

import '../language.dart';

enum NavModule {
  tasks,
  calendar,
  courses,
  focus,
  matrix,
  countdown,
  habits,
  notes,
  settings,
}

extension NavModuleExt on NavModule {
  bool get isRequired =>
      this == NavModule.tasks || this == NavModule.settings;

  String get label => switch (this) {
        NavModule.tasks => tr('任务', 'Tasks'),
        NavModule.calendar => tr('视图', 'Calendar'),
        NavModule.courses => tr('课表', 'Classes'),
        NavModule.focus => tr('番茄钟', 'Focus'),
        NavModule.matrix => tr('四象限', 'Matrix'),
        NavModule.countdown => tr('倒数纪念日', 'Countdowns'),
        NavModule.habits => tr('习惯打卡', 'Habits'),
        NavModule.notes => tr('随笔', 'Notes'),
        NavModule.settings => tr('设置', 'Settings'),
      };

  String get description => switch (this) {
        NavModule.tasks => tr('用清单管理工作和生活。', 'Organize work and life with lists.'),
        NavModule.calendar => tr('在日历视图中规划任务。', 'Plan tasks across calendar views.'),
        NavModule.courses => tr('查看课表与今日课程。', 'View weekly timetable and today\'s classes.'),
        NavModule.focus => tr('使用番茄计时，保持专注。', 'Stay focused with Pomodoro timer.'),
        NavModule.matrix => tr('关注重要且紧急的事情。', 'Focus on urgent and important tasks.'),
        NavModule.countdown => tr('记录每一个重要日子。', 'Track important dates and milestones.'),
        NavModule.habits => tr('每日习惯打勾与连续天数记录，无逾期压力。', 'Daily habit check-ins and streaks.'),
        NavModule.notes => tr('记录日常小事与碎片想法，支持图文、淡色卡与分类。', 'Quick notes for everyday thoughts and photos.'),
        NavModule.settings => tr('查看和修改设置项。', 'View and customize app settings.'),
      };

  IconData get icon => switch (this) {
        NavModule.tasks => Icons.check_box_outlined,
        NavModule.calendar => Icons.calendar_month_outlined,
        NavModule.courses => Icons.school_outlined,
        NavModule.focus => Icons.timer_outlined,
        NavModule.matrix => Icons.grid_view_rounded,
        NavModule.countdown => Icons.event_available_outlined,
        NavModule.habits => Icons.track_changes_rounded,
        NavModule.notes => Icons.sticky_note_2_outlined,
        NavModule.settings => Icons.settings_outlined,
      };
}

class NavModuleConfig {
  NavModuleConfig._();

  static const String prefsKey = 'nav_enabled_modules_v1';

  static const List<NavModule> defaultEnabled = [
    NavModule.tasks,
    NavModule.calendar,
    NavModule.courses,
    NavModule.focus,
    NavModule.settings,
  ];

  static List<NavModule> normalize(Iterable<NavModule> raw) {
    final result = <NavModule>[];
    final seen = <NavModule>{};
    for (final m in raw) {
      if (m == NavModule.settings) continue;
      if (seen.add(m)) result.add(m);
    }
    if (!seen.contains(NavModule.tasks)) {
      result.insert(0, NavModule.tasks);
    }
    result.add(NavModule.settings);
    return result;
  }

  static List<NavModule> disabledFor(List<NavModule> enabled) {
    final active = enabled.toSet();
    return NavModule.values.where((m) => !active.contains(m)).toList();
  }

  static List<NavModule> fromNames(List<String>? names) {
    if (names == null || names.isEmpty) {
      return List<NavModule>.from(defaultEnabled);
    }
    final byName = {for (final m in NavModule.values) m.name: m};
    final parsed = <NavModule>[];
    for (final n in names) {
      final hit = byName[n];
      if (hit != null) parsed.add(hit);
    }
    if (parsed.isEmpty) return List<NavModule>.from(defaultEnabled);
    return normalize(parsed);
  }

  static List<String> toNames(List<NavModule> list) =>
      normalize(list).map((m) => m.name).toList();
}
