import 'package:onschedule/language.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/attachment_item.dart';
import '../data/countdown_store.dart';
import '../data/course_semester_store.dart';
import '../data/focus_stats_store.dart';
import '../data/habit_store.dart';
import '../data/holiday_prefs_store.dart';
import '../data/note_store.dart';
import '../data/review_store.dart';
import '../data/synced_prefs_store.dart';
import '../models/countdown_item.dart';
import '../models/course_item.dart';
import '../models/focus_session.dart';
import '../models/habit_item.dart';
import '../models/holiday_engine.dart';
import '../models/nav_module.dart';
import '../models/note_item.dart';
import '../models/review_models.dart';
import '../models/subtask_item.dart';
import '../models/synced_prefs.dart';
import '../models/task_item.dart';
import '../models/task_list.dart';
import '../services/attachment_service.dart';
import '../services/backup.dart';
import '../services/built_in_alarm_service.dart';
import '../services/database_service.dart';
import '../services/desktop_service.dart';
import '../services/local_api_service.dart';
import '../services/reminder_service.dart';
import '../services/settings_service.dart';
import '../services/sync_service.dart';
import '../services/sync_history.dart';

enum TaskSort {
  smart('智能排序', 'Smart'),
  date('截止时间', 'Due date'),
  priority('优先级别', 'Priority');

  final String zh, en;
  String get label => tr(zh, en);
  const TaskSort(this.zh, this.en);
}

enum SmartFilter {
  all,
  overdue,
  today,
  next7Days,
  calendar,
  courses,
  focus,
  matrix,
  countdown,
  habits,
  notes,
  completed,
  trash,
}

class AppController extends ChangeNotifier {
  final theme = ValueNotifier(ThemeMode.system);
  Future<void> setDueHour(int hour) async {
    await ReminderService.instance.setHour(hour, _tasks);
    notifyListeners();
  }

  void setTheme(ThemeMode mode) {
    theme.value = mode;
    _prefs?.setString('theme', mode.name);
  }

  final _uuid = const Uuid();
  final DatabaseService _db;
  final VoidCallback? onCompleted, onFinish, onAlarm;
  void Function(String message, {bool isWarning})? onAlarmNotice;
  final bool enableLocalApi;
  LocalApiService? _localApi;
  bool get localApiRunning => _localApi?.isRunning ?? false;
  int? get localApiPort => _localApi?.port;

  List<BuiltInAlarmEntry> _windowAlarms = [];
  bool _canScheduleExactAlarms = true;
  bool _canUseFullScreenIntent = true;
  bool _syncingBuiltInAlarms = false;

  List<BuiltInAlarmEntry> get windowAlarms => List.unmodifiable(_windowAlarms);
  bool get canScheduleExactAlarms => _canScheduleExactAlarms;
  bool get canUseFullScreenIntent => _canUseFullScreenIntent;
  bool get taskAlarmEnabled => ReminderService.instance.taskAlarmEnabled;
  bool get courseAlarmEnabled => ReminderService.instance.courseAlarmEnabled;
  bool get fullScreenAlarmEnabled =>
      ReminderService.instance.fullScreenAlarmEnabled;
  String? get builtInAlarmLastSummary =>
      _prefs?.getString(BuiltInAlarmService.prefLastAuditSummary);

  TaskAlarmBadgeState alarmBadgeForTask(TaskItem task) =>
      BuiltInAlarmService.badgeForTask(
        task: task,
        now: DateTime.now(),
        taskAlarmEnabled: taskAlarmEnabled,
        canScheduleExact: _canScheduleExactAlarms,
        windowEntries: _windowAlarms,
      );

  List<CourseItem> _courses = [];
  CourseTableSettings _courseSettings = CourseTableSettings.defaults();

  List<NavModule> _enabledModules = List<NavModule>.from(NavModuleConfig.defaultEnabled);
  List<NavModule> get enabledModules => List.unmodifiable(_enabledModules);

  void _loadNavModules() {
    _enabledModules =
        NavModuleConfig.fromNames(_prefs?.getStringList(NavModuleConfig.prefsKey));
  }

  Future<void> updateEnabledModules(List<NavModule> next) async {
    _enabledModules = NavModuleConfig.normalize(next);
    final names = NavModuleConfig.toNames(_enabledModules);
    await _prefs?.setStringList(NavModuleConfig.prefsKey, names);
    _syncedPrefs = _syncedPrefs.copyWith(
      enabledModuleNames: names,
      updatedAt: DateTime.now().toUtc(),
    );
    await SyncedPrefsStore.save(_syncedPrefs);
    notifyListeners();
    _scheduleAutoSync();
  }

  List<HabitItem> _habits = [];
  List<HabitItem> get activeHabits =>
      _habits.where((h) => !h.isDeleted).toList(growable: false);

  Future<void> saveHabit(HabitItem item) async {
    final next = List<HabitItem>.from(_habits);
    final idx = next.indexWhere((h) => h.id == item.id);
    if (idx >= 0) {
      next[idx] = item;
    } else {
      next.add(item);
    }
    _habits = next;
    await HabitStore.replaceAll(_habits);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> deleteHabit(String id) async {
    final next = List<HabitItem>.from(_habits);
    final idx = next.indexWhere((h) => h.id == id);
    if (idx < 0) return;
    next[idx] = next[idx].copyWith(
      isDeleted: true,
      updatedAt: DateTime.now().toUtc(),
    );
    _habits = next;
    await HabitStore.replaceAll(_habits);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> toggleHabitDate(String id, DateTime date) async {
    final next = List<HabitItem>.from(_habits);
    final idx = next.indexWhere((h) => h.id == id);
    if (idx < 0) return;
    next[idx] = next[idx].toggleDate(date, DateTime.now().toUtc());
    _habits = next;
    await HabitStore.replaceAll(_habits);
    notifyListeners();
    _scheduleAutoSync();
  }

  List<FocusSessionRecord> _focusSessions = [];
  List<FocusSessionRecord> get focusSessions =>
      List.unmodifiable(_focusSessions);

  int get todayFocusMinutes {
    final now = DateTime.now();
    final sec = _focusSessions.where((s) {
      final d = s.startedAt.toLocal();
      return d.year == now.year && d.month == now.month && d.day == now.day;
    }).fold<int>(0, (sum, s) => sum + s.durationSeconds);
    return (sec / 60).round();
  }

  int get weekFocusMinutes {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final sec = _focusSessions.where((s) {
      final d = s.startedAt.toLocal();
      return !d.isBefore(monday);
    }).fold<int>(0, (sum, s) => sum + s.durationSeconds);
    return (sec / 60).round();
  }

  Future<void> recordFocusSession({
    String? taskId,
    required String taskTitle,
    required int durationSeconds,
    String mode = 'countdown',
  }) async {
    if (durationSeconds < 10) return;
    final now = DateTime.now().toUtc();
    final rec = FocusSessionRecord(
      id: _uuid.v4(),
      taskId: taskId,
      taskTitle: taskTitle.trim().isEmpty ? tr('自由专注', 'Free focus') : taskTitle.trim(),
      startedAt: now.subtract(Duration(seconds: durationSeconds)),
      durationSeconds: durationSeconds,
      mode: mode,
      updatedAt: now,
    );
    _focusSessions = [rec, ..._focusSessions];
    await FocusStatsStore.replaceAll(_focusSessions);
    notifyListeners();
    _scheduleAutoSync();
  }

  List<MoodCheckIn> _moodCheckIns = [];
  List<MoodCheckIn> get moodCheckIns => List.unmodifiable(_moodCheckIns);

  String? moodForDate(DateTime date) {
    final key = MoodCheckIn.dateKey(date);
    for (final m in _moodCheckIns) {
      if (m.date == key) return m.emoji;
    }
    return null;
  }

  Future<void> recordMoodCheckIn(DateTime date, String emoji) async {
    final key = MoodCheckIn.dateKey(date);
    final now = DateTime.now().toUtc();
    final next = _moodCheckIns.where((m) => m.date != key).toList();
    next.insert(0, MoodCheckIn(date: key, emoji: emoji, updatedAt: now));
    _moodCheckIns = next;
    await ReviewStore.replaceAll(_moodCheckIns);
    notifyListeners();
    _scheduleAutoSync();
  }

  List<NoteItem> _notes = [];
  List<NoteCategory> _noteCategories = [];

  List<NoteItem> get activeNotes {
    final list = _notes.where((n) => !n.isDeleted && !n.isTrashed).toList();
    list.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    return list;
  }

  List<NoteItem> get trashedNotes {
    final list = _notes.where((n) => !n.isDeleted && n.isTrashed).toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  List<NoteCategory> get noteCategories {
    final list = _noteCategories.where((c) => !c.isDeleted).toList();
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  Future<void> saveNote(NoteItem item) async {
    final next = List<NoteItem>.from(_notes);
    final idx = next.indexWhere((n) => n.id == item.id);
    if (idx >= 0) {
      next[idx] = item;
    } else {
      next.add(item);
    }
    _notes = next;
    await NoteStore.replaceAllNotes(_notes);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> trashNote(String id) async {
    final next = List<NoteItem>.from(_notes);
    final idx = next.indexWhere((n) => n.id == id);
    if (idx < 0) return;
    next[idx] = next[idx].copyWith(
      isTrashed: true,
      isPinned: false,
      updatedAt: DateTime.now().toUtc(),
    );
    _notes = next;
    await NoteStore.replaceAllNotes(_notes);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> restoreNote(String id) async {
    final next = List<NoteItem>.from(_notes);
    final idx = next.indexWhere((n) => n.id == id);
    if (idx < 0) return;
    next[idx] = next[idx].copyWith(
      isTrashed: false,
      updatedAt: DateTime.now().toUtc(),
    );
    _notes = next;
    await NoteStore.replaceAllNotes(_notes);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> deleteNotePermanently(String id) async {
    final next = List<NoteItem>.from(_notes);
    final idx = next.indexWhere((n) => n.id == id);
    if (idx < 0) return;
    next[idx] = next[idx].copyWith(
      isDeleted: true,
      isTrashed: true,
      updatedAt: DateTime.now().toUtc(),
    );
    _notes = next;
    await NoteStore.replaceAllNotes(_notes);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> emptyNoteTrash() async {
    final now = DateTime.now().toUtc();
    _notes = _notes
        .map((n) => n.isTrashed && !n.isDeleted
            ? n.copyWith(isDeleted: true, updatedAt: now)
            : n)
        .toList();
    await NoteStore.replaceAllNotes(_notes);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> saveNoteCategory(NoteCategory cat) async {
    final next = List<NoteCategory>.from(_noteCategories);
    final idx = next.indexWhere((c) => c.id == cat.id);
    if (idx >= 0) {
      next[idx] = cat;
    } else {
      next.add(cat);
    }
    _noteCategories = next;
    await NoteStore.replaceAllCategories(_noteCategories);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> deleteNoteCategory(String id) async {
    final now = DateTime.now().toUtc();
    final nextCats = List<NoteCategory>.from(_noteCategories);
    final idx = nextCats.indexWhere((c) => c.id == id);
    if (idx >= 0) {
      nextCats[idx] = nextCats[idx].copyWith(isDeleted: true, updatedAt: now);
      _noteCategories = nextCats;
      await NoteStore.replaceAllCategories(_noteCategories);
    }
    var notesChanged = false;
    final nextNotes = _notes.map((n) {
      if (n.categoryId == id && !n.isDeleted) {
        notesChanged = true;
        return n.copyWith(clearCategory: true, updatedAt: now);
      }
      return n;
    }).toList();
    if (notesChanged) {
      _notes = nextNotes;
      await NoteStore.replaceAllNotes(_notes);
    }
    notifyListeners();
    _scheduleAutoSync();
  }

  HolidayPreferences _holidayPrefs = HolidayPreferences.defaults();
  HolidayPreferences get holidayPrefs => _holidayPrefs;

  bool get showPublicHolidays => _holidayPrefs.showPublicHolidays;
  bool get showImportantFestivals => _holidayPrefs.showCommonFestivals;

  SyncedPrefs _syncedPrefs = SyncedPrefs.defaults();
  SyncedPrefs get syncedPrefs => _syncedPrefs;

  Future<void> updateSyncedPrefs(SyncedPrefs next) async {
    _syncedPrefs = next.copyWith(updatedAt: DateTime.now().toUtc());
    await SyncedPrefsStore.save(_syncedPrefs);
    notifyListeners();
    _scheduleAutoSync();
  }

  List<HolidayNotificationEvent> get upcomingHolidayNotifications {
    final now = DateTime.now();
    final events = <HolidayNotificationEvent>[
      ...HolidayEngine.buildUpcomingNotifications(now, _holidayPrefs),
    ];
    for (final c in _countdowns) {
      if (c.isDeleted || c.reminderDaysBefore == null) continue;
      final target = c.effectiveTargetDate(now);
      final lead = c.reminderDaysBefore!;
      final fireAt = DateTime(
        target.year,
        target.month,
        target.day - lead,
        _holidayPrefs.notifyHour,
        _holidayPrefs.notifyMinute,
      );
      if (fireAt.isAfter(now)) {
        final label = lead == 0
            ? tr('就是今天', 'is today')
            : tr('还有 $lead 天', 'in $lead day(s)');
        events.add(HolidayNotificationEvent(
          key: 'cd_${c.id}_${target.year}_${target.month}_${target.day}_$lead',
          title: '${c.emoji} ${c.title}',
          body: label,
          scheduledAt: fireAt,
        ));
      }
    }
    if (_syncedPrefs.habitReminderEnabled && activeHabits.isNotEmpty) {
      for (var d = 0; d < 7; d++) {
        final fireAt = DateTime(
          now.year,
          now.month,
          now.day + d,
          _syncedPrefs.habitReminderHour,
          _syncedPrefs.habitReminderMinute,
        );
        if (!fireAt.isAfter(now)) continue;
        events.add(HolidayNotificationEvent(
          key: 'habit_daily_${fireAt.year}_${fireAt.month}_${fireAt.day}',
          title: tr('习惯打卡提醒', 'Habit check-in'),
          body: tr('记得给今天的习惯打个勾', 'Remember to check in your habits today'),
          scheduledAt: fireAt,
        ));
      }
    }
    return events;
  }

  List<CountdownItem> get personalCountdowns =>
      _countdowns.where((c) => !c.isDeleted).toList(growable: false);

  Future<void> updateHolidayPrefs(HolidayPreferences next) async {
    _holidayPrefs = next.copyWith(updatedAt: DateTime.now().toUtc());
    await HolidayPrefsStore.save(_holidayPrefs, _prefs);
    notifyListeners();
    unawaited(_refreshWidget());
    unawaited(
      ReminderService.instance.rescheduleAll(
        _tasks,
        holidayEvents: upcomingHolidayNotifications,
      ),
    );
    _scheduleAutoSync();
  }

  Future<void> setShowPublicHolidays(bool value) async {
    await updateHolidayPrefs(_holidayPrefs.copyWith(showPublicHolidays: value));
  }

  Future<void> setShowImportantFestivals(bool value) async {
    await updateHolidayPrefs(_holidayPrefs.copyWith(showCommonFestivals: value));
  }

  Future<void> setBuiltInHolidayOverride(
    String id, {
    bool? isPinned,
    String? notes,
  }) async {
    final current = _holidayPrefs.overrides[id] ?? const HolidayOverride();
    final updated = current.copyWith(isPinned: isPinned, notes: notes);
    final nextOverrides =
        Map<String, HolidayOverride>.from(_holidayPrefs.overrides);
    if (updated.isEmpty) {
      nextOverrides.remove(id);
    } else {
      nextOverrides[id] = updated;
    }
    await updateHolidayPrefs(_holidayPrefs.copyWith(overrides: nextOverrides));
  }

  List<CountdownItem> _countdowns = [];
  List<CountdownItem> get countdowns {
    final now = DateTime.now();
    final active = <CountdownItem>[
      ..._countdowns.where((c) => !c.isDeleted),
      ...HolidayEngine.buildEnabledCountdownItems(now, _holidayPrefs),
    ];
    active.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      final da = a.daysDelta(now);
      final db = b.daysDelta(now);
      final aUpcoming = da >= 0;
      final bUpcoming = db >= 0;
      if (aUpcoming != bUpcoming) return aUpcoming ? -1 : 1;
      if (aUpcoming) return da.compareTo(db);
      return db.compareTo(da);
    });
    return active;
  }

  static const String _kWidgetCountdownIdKey = 'widget_countdown_id_v1';
  String? _widgetCountdownId;
  String? get widgetCountdownId => _widgetCountdownId;

  CountdownItem? get widgetCountdown {
    final active = countdowns;
    if (active.isEmpty) return null;
    if (_widgetCountdownId != null) {
      for (final c in active) {
        if (c.id == _widgetCountdownId) return c;
      }
    }
    if (_holidayPrefs.preferPersonalForHeroAndWidget) {
      for (final c in active) {
        if (c.isPinned || !c.isBuiltIn) return c;
      }
    }
    return active.first;
  }

  Future<void> setWidgetCountdownId(String? id) async {
    final normalized = (id == null || id.trim().isEmpty) ? null : id.trim();
    _widgetCountdownId = normalized;
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    if (normalized == null) {
      await prefs.remove(_kWidgetCountdownIdKey);
    } else {
      await prefs.setString(_kWidgetCountdownIdKey, normalized);
    }
    notifyListeners();
    unawaited(_refreshWidget());
  }

  Future<bool> requestPinAndroidWidget(String kind) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await const MethodChannel('onschedule/widget')
          .invokeMethod<bool>('requestPinWidget', {'kind': kind});
      return ok == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> refreshWidgetsNow() => _refreshWidget();

  Future<void> saveCountdown(CountdownItem item) async {
    final now = DateTime.now().toUtc();
    final updated = item.copyWith(updatedAt: now);
    final next = List<CountdownItem>.from(_countdowns);
    final idx = next.indexWhere((c) => c.id == updated.id);
    if (idx >= 0) {
      next[idx] = updated;
    } else {
      next.add(updated);
    }
    _countdowns = next;
    await CountdownStore.replaceAll(_countdowns);
    notifyListeners();
    unawaited(_refreshWidget());
    _scheduleAutoSync();
  }

  Future<void> deleteCountdown(String id) async {
    final next = List<CountdownItem>.from(_countdowns);
    final idx = next.indexWhere((c) => c.id == id);
    if (idx < 0) return;
    next[idx] = next[idx].copyWith(
      isDeleted: true,
      updatedAt: DateTime.now().toUtc(),
    );
    _countdowns = next;
    await CountdownStore.replaceAll(_countdowns);
    notifyListeners();
    unawaited(_refreshWidget());
    _scheduleAutoSync();
  }

  List<CourseItem> get courses => List.unmodifiable(_courses);
  CourseTableSettings get courseSettings => _courseSettings;

  List<CourseItem> coursesForDate(DateTime date) =>
      _courseSettings.coursesForDate(date, _courses);

  void _loadCourseSettings() {
    _courseSettings = CourseTableSettings.loadFromRaw(
      _prefs?.getString(CourseTableSettings.prefsKey),
    );
  }

  Future<void> _saveCourseSettings() async {
    await _prefs?.setString(
      CourseTableSettings.prefsKey,
      jsonEncode(_courseSettings.toJson()),
    );
  }

  Future<void> updateCourseSettings(CourseTableSettings next) async {
    _courseSettings = next;
    await _saveCourseSettings();
    unawaited(_persistAlarmSnapshots());
    notifyListeners();
    _scheduleAutoSync(immediate: true);
  }

  Future<void> saveCourse(CourseItem course) async {
    await _db.upsertCourse(course);
    _courses = await _db.getAllCourses();
    unawaited(_persistAlarmSnapshots());
    notifyListeners();
    _scheduleAutoSync(immediate: true);
  }

  Future<void> importCourses(
    List<CourseItem> items, {
    bool replace = false,
  }) async {
    final now = DateTime.now().toUtc();
    if (replace) {
      await _db.markAllCoursesDeleted(now);
    }
    await _db.upsertCourses(items);
    _courses = await _db.getAllCourses();
    unawaited(_persistAlarmSnapshots());
    notifyListeners();
    _scheduleAutoSync(immediate: true);
  }

  Future<void> deleteCourse(String id) async {
    CourseItem? hit;
    for (final c in _courses) {
      if (c.id == id) {
        hit = c;
        break;
      }
    }
    if (hit == null) return;
    await _db.upsertCourse(
      hit.copyWith(isDeleted: true, updatedAt: DateTime.now().toUtc()),
    );
    _courses = await _db.getAllCourses();
    unawaited(_persistAlarmSnapshots());
    notifyListeners();
    _scheduleAutoSync(immediate: true);
  }

  void scheduleCourseSync() => _scheduleAutoSync(immediate: true);

  /// Syncs courses via main WebDAV snapshot (`sync_data.json`) and also
  /// reconciles legacy `courses.json` for older builds.
  Future<({bool success, String message})> syncCoursesManually() async {
    if (!_webDavConfig.isConfigured) {
      return (
        success: false,
        message: tr('未配置 WebDAV 同步信息', 'WebDAV is not configured'),
      );
    }
    final mainRes = await syncNow(silent: true);
    final legacyRes =
        await SyncService.instance.syncCourses(_webDavConfig, _courseSettings);
    if (legacyRes.success) {
      if (legacyRes.settings != null) {
        _courseSettings = legacyRes.settings!;
        await _saveCourseSettings();
      }
      if (legacyRes.dataChanged) {
        _courses = await _db.getAllCourses();
        if (!_isSyncing) {
          await syncNow(silent: true);
        } else {
          _scheduleAutoSync();
        }
      }
    }
    _courses = await _db.getAllCourses();
    unawaited(_persistAlarmSnapshots());
    notifyListeners();
    final activeCount = _courses.where((c) => !c.isDeleted).length;
    if (mainRes.success || legacyRes.success) {
      return (
        success: true,
        message: tr('课表同步成功（共 $activeCount 门课）',
            'Courses synced ($activeCount courses)'),
      );
    }
    return (success: false, message: mainRes.message);
  }

  List<BuiltInAlarmEntry> _courseAlarmCandidates(DateTime refNow) {
    if (!_courseSettings.reminderEnabled || _courses.isEmpty) return const [];
    final local = refNow.toLocal();
    final out = <BuiltInAlarmEntry>[];
    for (var offset = 0; offset <= 1; offset++) {
      final day = DateTime(local.year, local.month, local.day + offset);
      final dKey = BuiltInAlarmService.dateKey(day);
      final dayCourses = _courseSettings.coursesForDate(day, _courses);
      for (final c in dayCourses) {
        final start = _courseSettings.startTimeFor(day, c);
        if (start == null) continue;
        final remindAt = start.subtract(
          Duration(minutes: _courseSettings.reminderMinutesBefore),
        );
        if (!BuiltInAlarmService.isInWindow(
            BuiltInAlarmService.dateKey(remindAt), local)) {
          continue;
        }
        final localRemind = remindAt.toLocal();
        out.add(BuiltInAlarmEntry(
          id: 'course_${c.id}_$dKey',
          source: AlarmSource.course,
          title: c.name,
          date: BuiltInAlarmService.dateKey(localRemind),
          hour: localRemind.hour,
          minute: localRemind.minute,
          triggerAtMs: localRemind.millisecondsSinceEpoch,
        ));
      }
    }
    return out;
  }

  Future<void> _persistAlarmSnapshots({
    TaskItem? changedTask,
    DateTime? previousReminderAt,
    bool removed = false,
    bool emitFeedback = false,
  }) async {
    if (enableLocalApi &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      await LocalApiService.writeActiveReminders(
        _tasks,
        ReminderService.instance.effectiveTime,
      );
    }
    if (_syncingBuiltInAlarms) return;
    _syncingBuiltInAlarms = true;
    try {
      final now = DateTime.now();
      var existing = BuiltInAlarmService.loadRegistry(_prefs);
      if (Platform.isAndroid) {
        final nativeStatus =
            await ReminderService.instance.getBuiltInAlarmsStatus();
        if (nativeStatus != null) {
          existing = nativeStatus.entries;
          _canScheduleExactAlarms = nativeStatus.canScheduleExact;
          _canUseFullScreenIntent = nativeStatus.canUseFullScreenIntent;
        }
      }
      final plan = BuiltInAlarmService.reconcileWindow(
        now: now,
        tasks: _tasks,
        courseCandidates: _courseAlarmCandidates(now),
        existing: existing,
        taskAlarmEnabled: taskAlarmEnabled,
        courseAlarmEnabled: courseAlarmEnabled,
      );
      _windowAlarms = plan.windowEntries;
      await BuiltInAlarmService.saveRegistry(_prefs, plan.windowEntries);

      final scheduledCount = plan.windowEntries
          .where((e) =>
              e.status == AlarmStatus.scheduled ||
              e.status == AlarmStatus.snoozed)
          .length;
      final firedCount = plan.windowEntries
          .where((e) => e.status == AlarmStatus.fired)
          .length;
      final summary = tr(
        '今明生效 $scheduledCount 个 · 已响过 $firedCount 个 · 已清理 ${plan.toCancel.length} 个',
        '$scheduledCount active · $firedCount fired · ${plan.toCancel.length} cleared',
      );
      await _prefs?.setString(BuiltInAlarmService.prefLastAuditSummary, summary);

      if (Platform.isAndroid) {
        final res = await ReminderService.instance.syncBuiltInAlarms(
          entries: plan.windowEntries,
          fullScreenEnabled: fullScreenAlarmEnabled,
        );
        _canScheduleExactAlarms = res.canScheduleExact;
      }

      if (emitFeedback && changedTask != null) {
        _emitAlarmFeedback(
          changedTask: changedTask,
          previousReminderAt: previousReminderAt,
          removed: removed,
          now: now,
        );
      }
      if (!_disposed) notifyListeners();
    } catch (e) {
      debugPrint('persistAlarmSnapshots: $e');
    } finally {
      _syncingBuiltInAlarms = false;
    }
  }

  String _relativeAlarmLabel(DateTime dt, DateTime now) {
    final local = dt.toLocal();
    final todayKey = BuiltInAlarmService.dateKey(now);
    final dKey = BuiltInAlarmService.dateKey(local);
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final dayLabel = dKey == todayKey ? tr('今天', 'Today') : tr('明天', 'Tomorrow');
    return '$dayLabel $hh:$mm';
  }

  void _emitAlarmFeedback({
    required TaskItem changedTask,
    required DateTime? previousReminderAt,
    required bool removed,
    required DateTime now,
  }) {
    if (!taskAlarmEnabled) return;
    final nextRem = changedTask.reminderAt?.toLocal();
    final prevRem = previousReminderAt?.toLocal();
    final title = BuiltInAlarmService.cleanTitle(changedTask.title);
    final nextInWindow = nextRem != null &&
        BuiltInAlarmService.isInWindow(
            BuiltInAlarmService.dateKey(nextRem), now);
    final prevInWindow = prevRem != null &&
        BuiltInAlarmService.isInWindow(
            BuiltInAlarmService.dateKey(prevRem), now);

    if (removed || changedTask.isCompleted || changedTask.isTrashed || changedTask.isDeleted) {
      if (prevInWindow) {
        onAlarmNotice?.call(
          tr('⏰ 已取消闹钟：${_relativeAlarmLabel(prevRem, now)} · $title',
              '⏰ Alarm cancelled: ${_relativeAlarmLabel(prevRem, now)} · $title'),
        );
      }
      return;
    }
    if (nextRem == null) {
      if (prevInWindow) {
        onAlarmNotice?.call(
          tr('⏰ 已取消闹钟：${_relativeAlarmLabel(prevRem, now)} · $title',
              '⏰ Alarm cancelled: ${_relativeAlarmLabel(prevRem, now)} · $title'),
        );
      }
      return;
    }
    if (nextInWindow && nextRem.isAfter(now)) {
      if (!_canScheduleExactAlarms && Platform.isAndroid) {
        onAlarmNotice?.call(
          tr('⚠️ 未获精确闹钟权限，闹钟可能延迟（点此授权）',
              '⚠️ Exact alarm permission missing; tap to enable'),
          isWarning: true,
        );
        return;
      }
      if (prevRem != null && prevRem != nextRem && prevInWindow) {
        final oldHh =
            '${prevRem.hour.toString().padLeft(2, '0')}:${prevRem.minute.toString().padLeft(2, '0')}';
        final newHh =
            '${nextRem.hour.toString().padLeft(2, '0')}:${nextRem.minute.toString().padLeft(2, '0')}';
        onAlarmNotice?.call(
          tr('⏰ 闹钟已更新：$oldHh → $newHh（旧闹钟已清理）',
              '⏰ Alarm updated: $oldHh → $newHh (old alarm cleared)'),
        );
      } else {
        onAlarmNotice?.call(
          tr('⏰ 闹钟已设好：${_relativeAlarmLabel(nextRem, now)} · $title',
              '⏰ Alarm set: ${_relativeAlarmLabel(nextRem, now)} · $title'),
        );
      }
      return;
    }
    if (nextRem.isAfter(now)) {
      onAlarmNotice?.call(
        tr('📅 提醒已保存，进入今明窗口后将自动设好闹钟',
            '📅 Reminder saved; alarm will arm automatically in the 2-day window'),
      );
    }
  }

  Future<void> refreshBuiltInAlarmsNow() async {
    await _persistAlarmSnapshots();
  }

  Future<void> setTaskAlarmEnabled(bool enabled) async {
    await ReminderService.instance.setTaskAlarmEnabled(enabled);
    await _persistAlarmSnapshots();
    await ReminderService.instance.rescheduleAll(
      _tasks,
      holidayEvents: upcomingHolidayNotifications,
    );
    notifyListeners();
  }

  Future<void> setCourseAlarmEnabled(bool enabled) async {
    await ReminderService.instance.setCourseAlarmEnabled(enabled);
    await _persistAlarmSnapshots();
    notifyListeners();
  }

  Future<void> setFullScreenAlarmEnabled(bool enabled) async {
    await ReminderService.instance.setFullScreenAlarmEnabled(enabled);
    await _persistAlarmSnapshots();
    notifyListeners();
  }

  Future<bool> triggerTestAlarm() => ReminderService.instance.triggerTestAlarm(
        fullScreenEnabled: fullScreenAlarmEnabled,
      );

  void Function(bool, Future<bool> Function())? completionNotice;
  SharedPreferences? _prefs;
  final _recent = <String, Timer>{};
  bool isNew(String id) => _recent.containsKey(id);
  String get _sortKey =>
      'task_sort_${_activeListId ?? _activeSmartFilter?.name}';
  bool get hideCompleted =>
      _searchQuery.trim().isEmpty &&
      ![SmartFilter.completed, SmartFilter.trash, SmartFilter.calendar]
          .contains(_activeSmartFilter);
  final _sorts = <String, TaskSort>{};
  TaskSort get taskSort => _sorts.putIfAbsent(_sortKey, () {
        final saved = _prefs?.getString(_sortKey);
        return TaskSort.values
                .where((mode) => mode.name == saved)
                .firstOrNull ??
            TaskSort.smart;
      });
  void setTaskSort(TaskSort mode) {
    _sorts[_sortKey] = mode;
    _prefs?.setString(_sortKey, mode.name);
    notifyListeners();
  }

  final _savingCompletion = <String>{};
  final _completionTimers = <String, Timer>{};

  AppController({
    DatabaseService? database,
    this.onCompleted,
    this.onFinish,
    this.onAlarm,
    this.enableLocalApi = false,
  }) : _db = database ?? DatabaseService.instance;

  bool isCompleting(String id) => _completionTimers.containsKey(id);

  // Keep the checked row in its original group while the write takes effect.
  bool _finished(TaskItem task) => task.isCompleted && !isCompleting(task.id);

  List<TaskList> _lists = [];
  List<TaskItem> _tasks = [];
  List<SubtaskItem> _subtasks = [];
  List<AttachmentItem> _attachments = [];

  SmartFilter? _activeSmartFilter = SmartFilter.today;
  String? _activeListId;
  String? _selectedTaskId;
  String _searchQuery = '';

  WebDavConfig _webDavConfig = const WebDavConfig();
  bool _restoring = false;
  final syncChanges = ValueNotifier<int>(0);
  bool _isSyncing = false;
  bool _syncQueued = false;
  bool _legacyCoursesChecked = false;
  bool _lastSyncFailed = false;
  String? _syncStatusMessage;
  Timer? _autoSyncDebounce;
  Timer? _periodicSyncTimer;
  DateTime? _lastSilentPullAt;

  bool _isLoading = true;

  List<TaskList> get lists => _lists;
  List<TaskItem> get allTasks => _tasks;
  SmartFilter? get activeSmartFilter => _activeSmartFilter;
  String? get activeListId => _activeListId;
  String? get selectedTaskId => _selectedTaskId;
  String get searchQuery => _searchQuery;
  WebDavConfig get webDavConfig => _webDavConfig;
  bool get isSyncing => _isSyncing;
  SyncHistory? get history =>
      _prefs == null ? null : SyncHistory(_prefs!, _webDavConfig);
  bool get waitingForNetwork =>
      _syncStatusMessage?.startsWith(tr('等待联网', 'Waiting for network')) ??
      false;
  Future<int> restoreVersion(ConflictVersion version) async {
    final task = version.task;
    final data = version.data;
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final copy = task.copyWith(
        id: id,
        title: tr('恢复 · ', 'Recovered · ') + task.title,
        listId: getListById(task.listId)?.id ?? TaskList.inboxId,
        isCompleted: false,
        clearCompletedAt: true,
        isDeleted: false,
        isTrashed: false,
        createdAt: now,
        updatedAt: now);
    final subs = [
      for (final row in data['subtasks'] ?? [])
        SubtaskItem.fromJson(row)
            .copyWith(id: _uuid.v4(), taskId: id, updatedAt: now)
    ];
    final files = <AttachmentItem>[];
    var missing = 0;
    final service = AttachmentService.instance;
    try {
      for (final row in data['attachments'] ?? []) {
        final item = AttachmentItem.fromJson(row);
        final source = await service.getLocalFile(item.remoteName);
        if (!await source.exists() || await source.length() != item.fileSize) {
          missing++;
          continue;
        }
        final newId = _uuid.v4();
        final name = newId +
            (item.remoteName.contains('.')
                ? '.${item.remoteName.split('.').last}'
                : '');
        final dest = await service.getLocalFile(name);
        files.add(item.copyWith(
            id: newId,
            taskId: id,
            remoteName: name,
            createdAt: now,
            updatedAt: now));
        await source.copy(dest.path);
      }
      await _db.applySyncedData(
          lists: [], tasks: [copy], subtasks: subs, attachments: files);
    } catch (_) {
      for (final file in files) {
        await service.deleteLocalFile(file.remoteName);
      }
      rethrow;
    }
    await _reloadFromDb(rescheduleReminders: true);
    notifyListeners();
    _scheduleAutoSync();
    return missing;
  }

  bool get lastSyncFailed => _lastSyncFailed;
  String? get syncStatusMessage => _syncStatusMessage;
  bool get isLoading => _isLoading;

  TaskItem? get selectedTask {
    if (_selectedTaskId == null) return null;
    for (final t in _tasks) {
      if (t.id == _selectedTaskId) return t;
    }
    return null;
  }

  String get currentSectionTitle {
    if (_searchQuery.trim().isNotEmpty) {
      return tr(
          '搜索："${_searchQuery.trim()}"', 'Search: “${_searchQuery.trim()}”');
    }
    if (_activeSmartFilter != null) {
      switch (_activeSmartFilter!) {
        case SmartFilter.all:
          return tr('全部任务', 'All tasks');
        case SmartFilter.overdue:
          return tr('逾期', 'Overdue');
        case SmartFilter.today:
          return tr('今天', 'Today');
        case SmartFilter.next7Days:
          return tr('最近7天', 'Next 7 days');
        case SmartFilter.focus:
          return tr('番茄钟', 'Focus');
        case SmartFilter.calendar:
          return tr('视图', 'Calendar');
        case SmartFilter.courses:
          return tr('课表', 'Classes');
        case SmartFilter.matrix:
          return tr('四象限', 'Matrix');
        case SmartFilter.countdown:
          return tr('倒数纪念日', 'Countdowns');
        case SmartFilter.habits:
          return tr('习惯打卡', 'Habits');
        case SmartFilter.notes:
          return tr('随笔', 'Notes');
        case SmartFilter.completed:
          return tr('已完成', 'Completed');
        case SmartFilter.trash:
          return tr('回收站', 'Trash');
      }
    }
    final list = getListById(_activeListId);
    return list?.displayName ?? tr('收集箱', 'Inbox');
  }

  TaskList? getListById(String? id) {
    if (id == null) return null;
    for (final l in _lists) {
      if (l.id == id) return l;
    }
    return null;
  }

  List<SubtaskItem>? _indexedSubtasks;
  List<AttachmentItem>? _indexedFiles;
  final _subsByTask = <String, List<SubtaskItem>>{};
  final _filesByTask = <String, List<AttachmentItem>>{};
  List<SubtaskItem> subtasksForTask(String taskId) {
    if (!identical(_indexedSubtasks, _subtasks)) {
      _indexedSubtasks = _subtasks;
      _subsByTask.clear();
      for (final row in _subtasks) {
        (_subsByTask[row.taskId] ??= []).add(row);
      }
      for (final group in _subsByTask.values) {
        group.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      }
    }
    return List.of(_subsByTask[taskId] ?? const []);
  }

  List<AttachmentItem> attachmentsForTask(String taskId) {
    if (!identical(_indexedFiles, _attachments)) {
      _indexedFiles = _attachments;
      _filesByTask.clear();
      for (final row in _attachments) {
        (_filesByTask[row.taskId] ??= []).add(row);
      }
      for (final group in _filesByTask.values) {
        group.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      }
    }
    return List.of(_filesByTask[taskId] ?? const []);
  }

  int countForSmartFilter(SmartFilter filter) {
    return _filterTasks(smart: filter, listId: null, query: '').length;
  }

  int countForList(String listId) {
    return _tasks
        .where((t) => !_finished(t) && !t.isTrashed && t.listId == listId)
        .length;
  }

  List<TaskItem> get widgetTasks => _filterTasks(
      smart: SmartFilter.all, listId: null, query: '', sort: TaskSort.smart);

  Future<void> _refreshWidget() async {
    if (!Platform.isAndroid) return;
    const channel = MethodChannel('onschedule/widget');
    final lang = language.value.languageCode;
    final zh = lang == 'zh';
    try {
      final rows = widgetTasks
          .take(4)
          .map((t) => {'id': t.id, 'title': t.title.replaceAll('\n', ' ')})
          .toList();
      await channel.invokeMethod<void>(
        'refresh',
        {'rows': rows, 'language': lang},
      );
      final item = widgetCountdown;
      if (item == null) {
        await channel.invokeMethod<void>(
          'refreshCountdown',
          {'empty': true, 'language': lang},
        );
      } else {
        final now = DateTime.now();
        final delta = item.daysDelta(now);
        final lunar = item.lunarDisplayLabel(now);
        final dateText = lunar != null
            ? '${item.effectiveDateLabel(now)} · $lunar'
            : item.effectiveDateLabel(now);
        final accent = item.resolveAccentColor(
          Brightness.dark,
          const Color(0xFF8AB4F8),
        );
        await channel.invokeMethod<void>('refreshCountdown', {
          'empty': false,
          'id': item.id,
          'title': item.title,
          'emoji': item.emoji,
          'daysText': delta == 0 ? (zh ? '今天' : 'Today') : '${delta.abs()}',
          'unitText': delta == 0 ? '' : (zh ? '天' : 'd'),
          'statusText': delta > 0
              ? (zh ? '还有' : 'Left')
              : delta == 0
                  ? (zh ? '就是今天' : 'Today')
                  : (zh ? '已过去' : 'Ago'),
          'dateText': dateText,
          // ignore: deprecated_member_use
          'accentColor': accent.value,
          'language': lang,
        });
      }
    } on PlatformException catch (e) {
      debugPrint('Widget: $e');
    } on MissingPluginException {
      debugPrint('Widget unavailable');
    }
  }

  Future<List<TaskItem>> changeDates(
      List<TaskItem> before, List<TaskItem> after) async {
    if (!await flushEdits()) throw StateError('Pending edits');
    final rows = await _db.changeDates(before, after);
    await _reloadFromDb(rescheduleReminders: true);
    notifyListeners();
    _scheduleAutoSync();
    return rows;
  }

  List<TaskItem> get visibleTasks {
    final rows = _filterTasks(
      smart: _activeSmartFilter,
      listId: _activeListId,
      query: _searchQuery,
      sort: taskSort,
    );
    return rows;
  }

  List<TaskItem> _filterTasks({
    required SmartFilter? smart,
    required String? listId,
    required String query,
    TaskSort? sort,
  }) {
    Iterable<TaskItem> items = _tasks;
    final q = query.trim().toLowerCase();

    if (q.isNotEmpty) {
      items = items.where(
        (t) =>
            !t.isTrashed &&
            (t.title.toLowerCase().contains(q) ||
                t.notes.toLowerCase().contains(q)),
      );
    } else if (smart != null) {
      final now = DateTime.now();
      final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);
      final endOf7Days = endOfToday.add(const Duration(days: 7));

      switch (smart) {
        case SmartFilter.all:
          items = items.where((t) => !_finished(t) && !t.isTrashed);
          break;
        case SmartFilter.overdue:
          items = items.where((t) =>
              !_finished(t) && !t.isTrashed && !t.isDeleted && t.isOverdue);
          break;
        case SmartFilter.today:
          final startOfToday = DateTime(now.year, now.month, now.day);
          final startOfTomorrow = DateTime(now.year, now.month, now.day + 1);
          items = items.where((t) {
            if (_finished(t) || t.isTrashed || t.dueDate == null) return false;
            final localDue = t.dueDate!.toLocal();
            return !localDue.isBefore(startOfToday) &&
                localDue.isBefore(startOfTomorrow);
          });
          break;
        case SmartFilter.next7Days:
          items = items.where((t) {
            if (_finished(t) || t.isTrashed || t.dueDate == null) return false;
            return !t.dueDate!.toLocal().isAfter(endOf7Days);
          });
          break;
        case SmartFilter.focus:
        case SmartFilter.courses:
        case SmartFilter.matrix:
        case SmartFilter.countdown:
        case SmartFilter.habits:
        case SmartFilter.notes:
          return [];
        case SmartFilter.calendar:
          items = items.where((t) => !t.isTrashed && t.dueDate != null);
          break;
        case SmartFilter.completed:
          items = items.where((t) => _finished(t) && !t.isTrashed);
          break;
        case SmartFilter.trash:
          items = items.where((t) => t.isTrashed);
          break;
      }
    } else if (listId != null) {
      items = items.where(
        (t) => !_finished(t) && !t.isTrashed && t.listId == listId,
      );
    }

    final result = items.toList();
    if (sort == null) return result;
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    int urgency(TaskItem task) {
      final due = task.dueDate;
      if (due != null && due.isBefore(now)) return 0;
      if (due != null && due.isBefore(tomorrow)) return 1;
      if (task.priority == TaskPriority.high) return 2;
      return due != null ? 3 : 4;
    }

    result.sort((a, b) {
      if (_finished(a) != _finished(b)) {
        return _finished(a) ? 1 : -1;
      }
      if (_finished(a) && _finished(b)) {
        final aTime = a.completedAt ?? a.updatedAt;
        final bTime = b.completedAt ?? b.updatedAt;
        final byCompleted = bTime.compareTo(aTime);
        if (byCompleted != 0) return byCompleted;
        final byUpdated = b.updatedAt.compareTo(a.updatedAt);
        if (byUpdated != 0) return byUpdated;
        final byCreated = b.createdAt.compareTo(a.createdAt);
        return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
      }
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      if (sort == TaskSort.smart) {
        final group = urgency(a).compareTo(urgency(b));
        if (group != 0) return group;
      }
      final priority = b.priority.value.compareTo(a.priority.value);
      if (sort == TaskSort.priority && priority != 0) return priority;
      final x = a.dueDate, y = b.dueDate;
      if (x == null && y != null) return 1;
      if (x != null && y == null) return -1;
      if (x != null && y != null && !x.isAtSameMomentAs(y)) {
        return x.compareTo(y);
      }
      if (priority != 0) return priority;
      final created = b.createdAt.compareTo(a.createdAt);
      return created != 0 ? created : a.id.compareTo(b.id);
    });
    return result;
  }

  bool get soundEnabled => _prefs?.getBool('taskSound') ?? true;
  void setSound(bool value) {
    _prefs?.setBool('taskSound', value);
    notifyListeners();
  }

  String get nickname =>
      _prefs?.getString('profileName') ?? tr('如期清单', 'OnSchedule');
  String? get avatar => _prefs?.getString('profileAvatar');
  Future<void> profile(String name, String? image) async {
    await _prefs?.setString('profileName', name);
    if (image != null) await _prefs?.setString('profileAvatar', image);
    notifyListeners();
  }

  Set<String> _past = {};
  int _pastOverflow = 0;
  int get completedCount =>
      _pastOverflow +
      {..._past, ..._tasks.where((t) => t.isCompleted).map((t) => t.id)}
          .difference(
              _tasks.where((t) => !t.isCompleted).map((t) => t.id).toSet())
          .length;
  String? loadError, syncWarning;
  Future<void> initialize() async {
    language.removeListener(_refreshWidget);
    loadError = null;
    syncWarning = null;
    language.addListener(_refreshWidget);
    _isLoading = true;
    notifyListeners();

    try {
      ReminderService.instance.onWindowsAlarm = onAlarm;
      await ReminderService.instance.init();
      _prefs = await SharedPreferences.getInstance();
      theme.value = ThemeMode.values
              .where((m) => m.name == _prefs?.getString('theme'))
              .firstOrNull ??
          ThemeMode.system;
    } catch (e) {
      debugPrint(e.runtimeType.toString());
    }
    try {
      _webDavConfig = await SettingsService.instance.loadWebDavConfig();
      if (_webDavConfig.username.trim().isNotEmpty &&
          _webDavConfig.password.isEmpty) {
        syncWarning =
            tr('同步密码不可用，请在设置中重新填写', 'Missing sync password. Check Settings.');
      } else if (_webDavConfig.isConfigured &&
          !WebDavConfig.safeEndpoint(_webDavConfig.serverUrl)) {
        syncWarning =
            tr('同步暂停，请在设置中改用 HTTPS', 'Sync paused. Use HTTPS in Settings.');
      }
    } catch (_) {
      syncWarning =
          tr('无法读取同步凭据，请在设置中重新配置', 'Cannot read credentials. Check Settings.');
    }
    try {
      await _reloadFromDb();
    } catch (e) {
      loadError = tr('本地数据加载失败，已暂停同步。请检查磁盘空间和文件权限。',
          'Local data unavailable. Sync paused. Check storage and permissions.');
    }
    if (loadError == null) {
      try {
        await ReminderService.instance.rescheduleAll(
          _tasks,
          holidayEvents: upcomingHolidayNotifications,
        );
      } catch (e) {
        debugPrint(e.runtimeType.toString());
      }
    }
    _isLoading = false;
    notifyListeners();

    if (loadError != null) return;
    if (enableLocalApi &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      _localApi ??= LocalApiService();
      unawaited(_localApi!
          .start(
            LocalApiAdapter(
              getLists: () => _lists,
              getTasks: () => _tasks,
              getSubtasks: subtasksForTask,
              createTask: createTask,
              updateTask: updateTask,
              completeTask: toggleTaskCompleted,
              addSubtask: addSubtask,
              getCourses: () => _courses,
              getCourseSettings: () => _courseSettings,
              importCourses: importCourses,
              syncNow: () => syncNow(silent: true),
              showWindow: () => DesktopService.instance.showWindow(),
            ),
          )
          .then((_) {
        if (!_disposed) notifyListeners();
      }).catchError((Object e) {
        debugPrint('LocalApi start failed: $e');
      }));
    }
    _startPeriodicSync();
    if (_webDavConfig.isConfigured && _webDavConfig.autoSync) {
      unawaited(syncNow(silent: true));
    } else if (Platform.isAndroid) {
      unawaited(_persistAlarmSnapshots());
    }
  }

  DateTime _lastDay = DateTime.now();
  void refreshDay() {
    final now = DateTime.now();
    if (DateUtils.isSameDay(now, _lastDay) &&
        !_tasks.any((t) =>
            !t.isCompleted &&
            t.dueDate != null &&
            !t.dueDate!.isBefore(_lastDay) &&
            t.dueDate!.isBefore(now))) {
      return;
    }
    _lastDay = now;
    notifyListeners();
  }

  void _startPeriodicSync() {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      refreshDay();
      syncIfDue(minInterval: const Duration(seconds: 50));
    });
  }

  void syncIfDue({Duration minInterval = const Duration(seconds: 15)}) {
    if (!_webDavConfig.isConfigured || !_webDavConfig.autoSync || _isSyncing) {
      return;
    }
    final now = DateTime.now();
    if (_lastSilentPullAt != null &&
        now.difference(_lastSilentPullAt!) < minInterval) {
      return;
    }
    _lastSilentPullAt = now;
    unawaited(syncNow(silent: true));
  }

  Future<void> _reloadFromDb({bool rescheduleReminders = false}) async {
    _loadCourseSettings();
    _loadNavModules();
    _widgetCountdownId = _prefs?.getString(_kWidgetCountdownIdKey);
    _holidayPrefs = await HolidayPrefsStore.load(_prefs);
    _syncedPrefs = await SyncedPrefsStore.load();
    if (_syncedPrefs.enabledModuleNames != null &&
        _syncedPrefs.enabledModuleNames!.isNotEmpty) {
      _enabledModules =
          NavModuleConfig.fromNames(_syncedPrefs.enabledModuleNames);
    }
    _habits = await HabitStore.loadAll();
    _notes = await NoteStore.loadAllNotes();
    _noteCategories = await NoteStore.loadAllCategories();
    _focusSessions = await FocusStatsStore.loadAll();
    _moodCheckIns = await ReviewStore.loadAll();
    _countdowns = await CountdownStore.loadAll();
    _lists = await _db.getAllLists();
    _courses = await _db.getAllCourses();
    final rows = await _db.getAllTasks(includeDeleted: true);
    _tasks = rows.where((t) => !t.isDeleted).toList();
    _past = {
      ...?_prefs?.getStringList('completedArchive'),
      for (final t in rows)
        if (t.isDeleted && t.isCompleted) t.id
    };
    _past.removeAll(rows.where((t) => !t.isCompleted).map((t) => t.id));
    if (_prefs != null) {
      final kept =
          await SyncService.persistBoundedCompletedArchive(_prefs!, _past);
      _past = kept.toSet();
      _pastOverflow =
          _prefs!.getInt(SyncService.completedArchiveOverflowKey) ?? 0;
    }
    unawaited(_refreshWidget());
    _subtasks = await _db.getAllSubtasks();
    _attachments = await _db.getAllAttachments();
    if (rescheduleReminders) {
      await ReminderService.instance.rescheduleAll(
        _tasks,
        holidayEvents: upcomingHolidayNotifications,
      );
    }
    unawaited(_persistAlarmSnapshots());
  }

  void selectSmartFilter(SmartFilter filter) {
    _activeSmartFilter = filter;
    _activeListId = null;
    notifyListeners();
  }

  void selectList(String listId) {
    _activeSmartFilter = null;
    _activeListId = listId;
    notifyListeners();
  }

  void selectTask(String? taskId) {
    _selectedTaskId = taskId;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  // ---------- Lists ----------

  Future<void> addList(String name, int colorValue) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final list = TaskList(
      id: _uuid.v4(),
      name: trimmed,
      colorValue: colorValue,
      sortOrder: _lists.length,
      updatedAt: DateTime.now().toUtc(),
    );
    await _db.upsertList(list);
    _lists = await _db.getAllLists();
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> updateList(TaskList list, String name, int colorValue) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await _db.upsertList(
      list.copyWith(
        name: trimmed,
        colorValue: colorValue,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    _lists = await _db.getAllLists();
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> reorderCustomLists(int oldIndex, int newIndex) async {
    final inbox =
        _lists.where((l) => l.id == TaskList.inboxId).toList(growable: false);
    final custom =
        _lists.where((l) => l.id != TaskList.inboxId).toList(growable: true);
    if (oldIndex < 0 || oldIndex >= custom.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    if (newIndex < 0 || newIndex >= custom.length || oldIndex == newIndex) {
      return;
    }

    final moved = custom.removeAt(oldIndex);
    custom.insert(newIndex, moved);

    final now = DateTime.now().toUtc();
    final updatedCustom = <TaskList>[];
    for (var i = 0; i < custom.length; i++) {
      final item = custom[i];
      final targetOrder = i + 1;
      if (item.sortOrder != targetOrder) {
        updatedCustom
            .add(item.copyWith(sortOrder: targetOrder, updatedAt: now));
      } else {
        updatedCustom.add(item);
      }
    }

    _lists = [
      ...inbox.map((l) => l.sortOrder == 0 ? l : l.copyWith(sortOrder: 0)),
      ...updatedCustom,
    ];
    notifyListeners();

    for (final item in updatedCustom) {
      await _db.upsertList(item);
    }
    _scheduleAutoSync();
  }

  Future<void> deleteList(String listId,
          {String destination = TaskList.inboxId, bool trash = false}) =>
      deleteLists({listId}, destination: destination, trash: trash);

  Future<void> deleteLists(Set<String> ids,
      {String destination = TaskList.inboxId, bool trash = false}) async {
    await _writes;
    if (ids.contains(TaskList.inboxId) ||
        ids.contains(destination) ||
        !lists.any((l) => l.id == destination)) {
      return;
    }
    final now = DateTime.now().toUtc();
    await _db.applySyncedData(lists: [
      for (final list in lists)
        if (ids.contains(list.id))
          list.copyWith(isDeleted: true, updatedAt: now)
    ], tasks: [
      for (final t in _tasks)
        if (ids.contains(t.listId))
          t.copyWith(
              listId: destination,
              isTrashed: trash || t.isTrashed,
              updatedAt: now)
    ], subtasks: [], attachments: []);
    if (ids.contains(_activeListId)) {
      _activeSmartFilter = SmartFilter.all;
      _activeListId = null;
    }
    await _reloadFromDb(rescheduleReminders: true);
    notifyListeners();
    _scheduleAutoSync();
  }

  // ---------- Tasks ----------

  Future<TaskItem> createTask({
    required String title,
    String? listId,
    String notes = '',
    TaskPriority priority = TaskPriority.none,
    DateTime? dueDate,
    DateTime? reminderAt,
    RepeatRule repeatRule = RepeatRule.none,
    String? repeatCustom,
    bool isFixed = false,
  }) async {
    final now = DateTime.now().toUtc();
    final targetListId = listId ?? _activeListId ?? TaskList.inboxId;
    final task = TaskItem(
      id: _uuid.v4(),
      listId: targetListId,
      title: title.trim(),
      notes: notes,
      priority: priority,
      dueDate: dueDate?.toUtc(),
      reminderAt: reminderAt?.toUtc(),
      repeatRule: repeatRule,
      repeatCustom: repeatRule == RepeatRule.custom ? repeatCustom : null,
      isFixed: isFixed,
      createdAt: now,
      updatedAt: now,
    );
    await _db.upsertTask(task);
    await ReminderService.instance.scheduleForTask(task);
    _tasks = [task, ..._tasks];
    unawaited(_refreshWidget());
    _recent[task.id] = Timer(const Duration(milliseconds: 850), () {
      _recent.remove(task.id);
    });
    _selectedTaskId = task.id;
    notifyListeners();
    _scheduleAutoSync();
    unawaited(
      _persistAlarmSnapshots(
        changedTask: task,
        emitFeedback: task.reminderAt != null,
      ),
    );
    return task;
  }

  final subtaskDrafts = <String, String>{};
  final _pendingText = <String, ({String? title, String? notes})>{};
  final editFlushers = <VoidCallback>{};
  Future<bool> flushEdits() async {
    for (final flush in editFlushers.toList()) {
      flush();
    }
    await _writes;
    return _pendingText.isEmpty;
  }

  Future<void> _writes = Future.value();
  String? saveError;
  bool _disposed = false;
  Future<void> saveText(String id, {String? title, String? notes}) {
    if (title == null && notes == null) return _writes;
    final old = _pendingText[id];
    final patch = (title: title ?? old?.title, notes: notes ?? old?.notes);
    _pendingText[id] = patch;
    return _writes = _writes.then((_) async {
      if (_pendingText[id] != patch) return;
      try {
        final saved = await _db.patchText(id, patch.title, patch.notes);
        if (_pendingText[id] == patch) _pendingText.remove(id);
        if (saved == null || _disposed) return;
        _tasks = [
          for (final t in _tasks)
            if (t.id == id) saved else t
        ];
        if (_pendingText.isEmpty) saveError = null;
        notifyListeners();
        _scheduleAutoSync();
        unawaited(_refreshWidget());
        await ReminderService.instance.scheduleForTask(saved);
        if (patch.title != null && saved.reminderAt != null) {
          unawaited(_persistAlarmSnapshots());
        }
      } catch (e) {
        if (!_disposed) {
          saveError = tr('编辑未能保存，请重试', 'Could not save edits. Retry.');
          notifyListeners();
        }
      }
    });
  }

  void retryText() {
    for (final e in _pendingText.entries.toList()) {
      saveText(e.key, title: e.value.title, notes: e.value.notes);
    }
  }

  Future<void> _cleanupAlarmsForTasks(Iterable<String> taskIds) async {
    final ids = taskIds.where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return;
    if (enableLocalApi && Platform.isWindows) {
      unawaited(LocalApiService.cancelWindowsTaskAlarms(ids));
    }
    unawaited(_persistAlarmSnapshots());
  }

  Future<void> updateTask(TaskItem updated) async {
    await _writes;
    final latest = _tasks.where((t) => t.id == updated.id).firstOrNull;
    final previousReminder = latest?.reminderAt;
    if (latest != null && updated.updatedAt.isBefore(latest.updatedAt)) {
      updated = updated.copyWith(title: latest.title, notes: latest.notes);
    }
    final saved = updated.copyWith(updatedAt: DateTime.now().toUtc());
    await _db.upsertTask(saved);
    await ReminderService.instance.scheduleForTask(saved);
    _tasks = [saved, ..._tasks.where((t) => t.id != saved.id)];
    unawaited(_refreshWidget());
    notifyListeners();
    _scheduleAutoSync();
    final reminderChanged = previousReminder != saved.reminderAt ||
        saved.isCompleted ||
        saved.isTrashed ||
        saved.isDeleted ||
        (latest != null && latest.title != saved.title);
    unawaited(
      _persistAlarmSnapshots(
        changedTask: saved,
        previousReminderAt: previousReminder,
        removed: saved.isCompleted || saved.isTrashed || saved.isDeleted,
        emitFeedback: reminderChanged &&
            (previousReminder != null || saved.reminderAt != null),
      ),
    );
  }

  Future<void> toggleTaskPinned(TaskItem task) async {
    await updateTask(task.copyWith(isPinned: !task.isPinned));
  }

  Future<void> toggleTaskCompleted(TaskItem task) async {
    if (isCompleting(task.id) || !_savingCompletion.add(task.id)) return;
    try {
      if (!task.isCompleted) {
        _completionTimers[task.id] =
            Timer(const Duration(milliseconds: 800), () {
          _completionTimers.remove(task.id);
          notifyListeners();
        });
        notifyListeners();
        if (soundEnabled) onCompleted?.call();
      }
      final now = DateTime.now();
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      bool dueToday(TaskItem t) =>
          !t.isCompleted &&
          !t.isTrashed &&
          !t.isDeleted &&
          (t.dueDate?.isBefore(tomorrow) ?? false);
      final today = dueToday(task);
      await _writes;
      task = _tasks.where((t) => t.id == task.id).firstOrNull ?? task;
      final next = await _saveCompletion(task);
      if (!task.isCompleted) {
        unawaited(_cleanupAlarmsForTasks([task.id]));
        final finish = today && !_tasks.any(dueToday) && !_celebrated;
        if (finish) {
          _celebrated = true;
          if (soundEnabled) onFinish?.call();
        }
        completionNotice?.call(finish, () => _undo(task, next));
      }
    } catch (_) {
      _completionTimers.remove(task.id)?.cancel();
      notifyListeners();
      rethrow;
    } finally {
      _savingCompletion.remove(task.id);
      if (_savingCompletion.isEmpty) _celebrated = false;
    }
  }

  bool _celebrated = false;
  Future<bool> _undo(TaskItem original, TaskItem? next) async {
    final current = _tasks
        .where((t) => t.id == original.id && t.isCompleted && !t.isTrashed)
        .firstOrNull;
    if (current == null) return false;
    final now = DateTime.now().toUtc();
    final restored = current.copyWith(
        isCompleted: false,
        clearCompletedAt: true,
        repeatRule: original.repeatRule,
        updatedAt: now);
    if (next != null) {
      final copy = _tasks.where((t) => t.id == next.id).firstOrNull;
      if (copy == null ||
          copy.updatedAt.millisecondsSinceEpoch !=
              next.updatedAt.millisecondsSinceEpoch ||
          attachmentsForTask(next.id).isNotEmpty ||
          subtasksForTask(next.id).any((s) =>
              s.updatedAt.millisecondsSinceEpoch !=
              next.updatedAt.millisecondsSinceEpoch)) {
        return false;
      }
      await _db.undoRepeat(restored, next.id, now);
      await ReminderService.instance.cancelForTask(next.id);
    } else {
      await _db.upsertTask(restored);
    }
    _completionTimers.remove(original.id)?.cancel();
    await ReminderService.instance.scheduleForTask(restored);
    await _reloadFromDb();
    notifyListeners();
    _scheduleAutoSync();
    return true;
  }

  Future<TaskItem?> _saveCompletion(TaskItem task) async {
    TaskItem? spawned;
    final now = DateTime.now().toUtc();
    final rows = <TaskItem>[];
    final children = <SubtaskItem>[];
    final nextCompleted = !task.isCompleted;

    if (nextCompleted && task.repeatRule != RepeatRule.none) {
      final baseDue = (task.dueDate ?? now).toLocal();
      final nextDue = task.nextRepeatOccurrence(baseDue);
      DateTime? nextReminder;
      if (task.reminderAt != null && nextDue != null) {
        final offset = task.reminderAt!.toLocal().difference(baseDue);
        nextReminder = nextDue.add(offset);
      }

      // Mark current as completed
      rows.add(
        task.copyWith(
          isCompleted: true,
          completedAt: now,
          repeatRule: RepeatRule.none,
          clearRepeatCustom: true,
          updatedAt: now,
        ),
      );

      // Spawn next recurring task
      if (nextDue != null) {
        final nextTask = TaskItem(
          id: _uuid.v4(),
          listId: task.listId,
          title: task.title,
          notes: task.notes,
          priority: task.priority,
          dueDate: nextDue.toUtc(),
          reminderAt: nextReminder?.toUtc(),
          repeatRule: task.repeatRule,
          repeatCustom: task.repeatCustom,
          createdAt: now,
          updatedAt: now,
        );
        spawned = nextTask;
        rows.add(nextTask);

        // Clone subtasks to the next occurrence (reset to incomplete)
        final existingSubtasks = subtasksForTask(task.id);
        for (final sub in existingSubtasks) {
          children.add(
            SubtaskItem(
              id: _uuid.v4(),
              taskId: nextTask.id,
              title: sub.title,
              isCompleted: false,
              sortOrder: sub.sortOrder,
              updatedAt: now,
            ),
          );
        }
      }
    } else {
      final updated = task.copyWith(
        isCompleted: nextCompleted,
        completedAt: nextCompleted ? now : null,
        clearCompletedAt: !nextCompleted,
        updatedAt: now,
      );
      rows.add(updated);
    }

    await _db.applySyncedData(
        lists: [], tasks: rows, subtasks: children, attachments: []);
    await _reloadFromDb(rescheduleReminders: true);
    notifyListeners();
    _scheduleAutoSync();
    return spawned;
  }

  Future<void> deleteTask(TaskItem task) async {
    await deleteTasksBatch([task]);
  }

  Future<void> deleteTasksBatch(List<TaskItem> tasksToDelete) async {
    await _writes;
    final requested = {
      for (final task in tasksToDelete) task.id: task.isTrashed
    };
    final rows =
        _tasks.where((task) => requested[task.id] == task.isTrashed).toList();
    if (rows.isEmpty) return;
    final now = DateTime.now().toUtc();
    final permanent = rows.where((t) => t.isTrashed).map((t) => t.id).toSet();
    final files = [
      for (final a in _attachments)
        if (permanent.contains(a.taskId))
          a.copyWith(isDeleted: true, updatedAt: now)
    ];
    await _db.applySyncedData(lists: [], tasks: [
      for (final task in rows)
        task.copyWith(
            isDeleted: task.isTrashed, isTrashed: true, updatedAt: now)
    ], subtasks: [
      for (final s in _subtasks)
        if (permanent.contains(s.taskId))
          s.copyWith(isDeleted: true, updatedAt: now)
    ], attachments: files);
    for (final task in rows) {
      if (task.id == _selectedTaskId) _selectedTaskId = null;
      subtaskDrafts.remove(task.id);
    }
    await _reloadFromDb(rescheduleReminders: true);
    notifyListeners();
    _scheduleAutoSync();
    unawaited(_cleanupAlarmsForTasks(rows.map((t) => t.id)));
    for (final file in files) {
      try {
        await AttachmentService.instance.deleteLocalFile(file.remoteName);
      } on FileSystemException catch (e) {
        debugPrint('Attachment cleanup: $e');
      }
    }
  }

  Future<void> restoreTasksBatch(List<TaskItem> tasksToRestore) async {
    await _writes;
    final ids = tasksToRestore.map((t) => t.id).toSet();
    final now = DateTime.now().toUtc();
    await _db.applySyncedData(lists: [], tasks: [
      for (final t in _tasks)
        if (t.isTrashed && ids.contains(t.id))
          t.copyWith(isTrashed: false, updatedAt: now)
    ], subtasks: [], attachments: []);
    if (ids.contains(_selectedTaskId)) _selectedTaskId = null;
    await _reloadFromDb(rescheduleReminders: true);
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<int> emptyTrash() async {
    final trashed = _tasks.where((t) => t.isTrashed).toList();
    await deleteTasksBatch(trashed);
    return trashed.length;
  }

  Future<int> clearCompletedTasks() async {
    final completed =
        _tasks.where((t) => t.isCompleted && !t.isTrashed).toList();
    await deleteTasksBatch(completed);
    return completed.length;
  }

  // ---------- Subtasks ----------

  Future<void> addSubtask(String taskId, String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final existing = subtasksForTask(taskId);
    final sub = SubtaskItem(
      id: _uuid.v4(),
      taskId: taskId,
      title: trimmed,
      sortOrder: existing.length,
      updatedAt: DateTime.now().toUtc(),
    );
    await _db.upsertSubtask(sub);
    _subtasks = await _db.getAllSubtasks();
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> toggleSubtask(SubtaskItem sub) async {
    await _db.upsertSubtask(
      sub.copyWith(
        isCompleted: !sub.isCompleted,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    _subtasks = await _db.getAllSubtasks();
    notifyListeners();
    _scheduleAutoSync();
  }

  Future<void> deleteSubtask(SubtaskItem sub) async {
    await _db.upsertSubtask(
      sub.copyWith(
        isDeleted: true,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
    _subtasks = await _db.getAllSubtasks();
    notifyListeners();
    _scheduleAutoSync();
  }

  // ---------- Attachments ----------

  Future<int> pickAndAddAttachments(
    String taskId, {
    bool imagesOnly = false,
  }) async {
    final picked = await AttachmentService.instance.pickAttachments(
      taskId: taskId,
      imagesOnly: imagesOnly,
    );
    if (picked.isEmpty) return 0;
    await _db.applySyncedData(
        lists: [], tasks: [], subtasks: [], attachments: picked);
    _attachments = await _db.getAllAttachments();
    notifyListeners();
    _scheduleAutoSync();
    return picked.length;
  }

  Future<int> addAttachmentsFromPaths(String taskId, List<String> paths) async {
    final added = await AttachmentService.instance.addFilesFromPaths(
      taskId: taskId,
      paths: paths,
    );
    if (added.isEmpty) return 0;
    await _db.applySyncedData(
        lists: [], tasks: [], subtasks: [], attachments: added);
    _attachments = await _db.getAllAttachments();
    notifyListeners();
    _scheduleAutoSync();
    return added.length;
  }

  Future<bool> pasteClipboardImageAttachment(String taskId) async {
    final att = await AttachmentService.instance.pasteImageFromWindowsClipboard(
      taskId: taskId,
    );
    if (att == null) return false;
    await _db.upsertAttachment(att);
    _attachments = await _db.getAllAttachments();
    notifyListeners();
    _scheduleAutoSync();
    return true;
  }

  Future<void> deleteAttachment(AttachmentItem att,
      {required Future<bool> Function() offerUndo}) async {
    await _db.upsertAttachment(
      att.copyWith(isDeleted: true, updatedAt: DateTime.now().toUtc()),
    );
    _attachments = await _db.getAllAttachments();
    notifyListeners();
    _scheduleAutoSync();
    final undo = await offerUndo();
    final all = await _db.getAllAttachments(includeDeleted: true);
    if (!all.any((row) => row.id == att.id && row.isDeleted)) return;
    if (!undo) {
      await AttachmentService.instance.deleteLocalFile(att.remoteName);
      return;
    }
    if (!_tasks.any((task) => task.id == att.taskId && !task.isDeleted)) return;
    await _db.upsertAttachment(
        att.copyWith(isDeleted: false, updatedAt: DateTime.now().toUtc()));
    _attachments = await _db.getAllAttachments();
    notifyListeners();
    _scheduleAutoSync();
  }

  // ---------- Sync ----------

  Future<void> saveWebDavConfig(WebDavConfig config) async {
    await SettingsService.instance.saveWebDavConfig(config);
    _webDavConfig = config;
    _legacyCoursesChecked = false;
    syncWarning = null;
    notifyListeners();
  }

  void _scheduleAutoSync({bool immediate = false}) {
    unawaited(_persistAlarmSnapshots());
    if (!_webDavConfig.isConfigured || !_webDavConfig.autoSync) return;
    _autoSyncDebounce?.cancel();
    if (immediate) {
      if (_isSyncing) {
        _syncQueued = true;
      } else {
        unawaited(syncNow(silent: true));
      }
      return;
    }
    _autoSyncDebounce = Timer(const Duration(seconds: 4), () {
      if (_isSyncing) {
        _syncQueued = true;
      } else {
        unawaited(syncNow(silent: true));
      }
    });
  }

  void flushPendingSync() {
    if (_autoSyncDebounce?.isActive != true) return;
    _autoSyncDebounce?.cancel();
    if (!_webDavConfig.isConfigured || !_webDavConfig.autoSync) return;
    if (_isSyncing) {
      _syncQueued = true;
    } else {
      unawaited(syncNow(silent: true));
    }
  }

  Future<SyncResult> syncNow(
      {bool silent = false, SyncConfirmation? confirm}) async {
    if (loadError != null || syncWarning != null) {
      return SyncResult(
          success: false,
          message: loadError ?? syncWarning!,
          syncedAt: DateTime.now());
    }
    if (_isSyncing || _restoring) {
      if (silent && !_restoring) {
        _syncQueued = true;
      }
      return SyncResult(
        success: false,
        message: tr('正在同步中，请稍候…', 'Sync in progress…'),
        syncedAt: DateTime.now(),
      );
    }
    _isSyncing = true;
    if (!silent) {
      _syncStatusMessage = tr('正在与 WebDAV 同步…', 'Syncing with WebDAV…');
    }
    syncChanges.value++;

    final journal = history;
    try {
      if (!await flushEdits()) {
        return SyncResult(
            success: false,
            message: saveError ?? tr('请先保存编辑', 'Save edits first'),
            syncedAt: DateTime.now());
      }
      final result =
          await SyncService.instance.syncNow(_webDavConfig, confirm: confirm);
      try {
        await journal?.log(result.message);
      } catch (e) {
        debugPrint('Sync history: $e');
      }
      if (result.success) {
        _lastSyncFailed = false;
        _webDavConfig = _webDavConfig.copyWith(lastSyncAt: result.syncedAt);
      } else {
        _lastSyncFailed = true;
      }
      if (result.dataChanged) {
        await _reloadFromDb(rescheduleReminders: true);
        notifyListeners();
      }
      if (result.success && _courses.isEmpty && !_legacyCoursesChecked) {
        _legacyCoursesChecked = true;
        final legacy = await SyncService.instance
            .pullLegacyCoursesIfPresent(_webDavConfig, _courseSettings);
        if (legacy.imported) {
          if (legacy.settings != null) {
            _courseSettings = legacy.settings!;
            await _saveCourseSettings();
          }
          _courses = await _db.getAllCourses();
          unawaited(_persistAlarmSnapshots());
          notifyListeners();
          _syncQueued = true;
        }
      }
      if (result.success && Platform.isAndroid) {
        unawaited(_persistAlarmSnapshots());
      }
      _syncStatusMessage = result.message;
      return result;
    } finally {
      _isSyncing = false;
      syncChanges.value++;
      if (_syncQueued &&
          !_disposed &&
          _webDavConfig.isConfigured &&
          _webDavConfig.autoSync) {
        _syncQueued = false;
        unawaited(syncNow(silent: true));
      }
    }
  }

  // ---------- Local JSON Backup / Restore ----------

  Future<String> exportBackupJson() async {
    if (!await flushEdits()) throw StateError(saveError ?? "Unsaved edits");
    final lists = await _db.getAllLists();
    final tasks = await _db.getAllTasks();
    final subtasks = await _db.getAllSubtasks();
    final attachments = await _db.getAllAttachments();
    final courses = await _db.getAllCourses();
    final semesterArchives = await CourseSemesterStore.loadAll();
    final countdownItems = await CountdownStore.loadAll();
    final payload = {
      'app': 'OnSchedule',
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'lists': lists.map((e) => e.toJson()).toList(),
      'tasks': tasks.map((e) => e.toJson()).toList(),
      'subtasks': subtasks.map((e) => e.toJson()).toList(),
      'attachments': attachments.map((e) => e.toJson()).toList(),
      'courses': courses.map((e) => e.toJson()).toList(),
      'courseSettings': _courseSettings.toJson(),
      'semesterArchives': semesterArchives.map((e) => e.toJson()).toList(),
      'countdowns': countdownItems.map((e) => e.toJson()).toList(),
      'holidayPrefs': _holidayPrefs.toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<String> importBackup(Backup backup) async {
    if (_isSyncing || _restoring) {
      throw StateError(
          tr('正在同步或恢复，请稍后重试', 'Sync or restore in progress. Try later.'));
    }
    _restoring = true;
    try {
      final data = jsonDecode(backup.json);
      final now = DateTime.now().toUtc();
      final lists = [
        for (final row in data['lists'])
          TaskList.fromJson(row).copyWith(isDeleted: false, updatedAt: now)
      ];
      final tasks = [
        for (final row in data['tasks'])
          TaskItem.fromJson(row).copyWith(isDeleted: false, updatedAt: now)
      ];
      final subs = [
        for (final row in data['subtasks'] ?? [])
          SubtaskItem.fromJson(row).copyWith(isDeleted: false, updatedAt: now)
      ];
      final attachments = Backup.attachments(data)
          .map((a) => a.copyWith(isDeleted: false, updatedAt: now))
          .toList();
      final restoredCourses = <CourseItem>[
        if (data['courses'] is List)
          for (final row in data['courses'] as List)
            if (row is Map)
              CourseItem.fromJson(Map<String, dynamic>.from(row))
                  .copyWith(isDeleted: false, updatedAt: now),
      ];
      await backup.restore(
          AttachmentService.instance.getLocalFile,
          () => _db.applySyncedData(
              lists: lists,
              tasks: tasks,
              subtasks: subs,
              attachments: attachments));
      if (restoredCourses.isNotEmpty) {
        await _db.upsertCourses(restoredCourses);
      }
      if (data['courseSettings'] is Map) {
        _courseSettings = CourseTableSettings.fromJson(
          Map<String, dynamic>.from(data['courseSettings'] as Map),
        ).copyWith(updatedAt: now);
        await _saveCourseSettings();
      }
      if (data['semesterArchives'] is List) {
        final incomingArchives = [
          for (final row in data['semesterArchives'] as List)
            if (row is Map)
              CourseSemesterArchive.fromJson(Map<String, dynamic>.from(row)),
        ].where((a) => a.id.isNotEmpty).toList();
        final existingArchives = await CourseSemesterStore.loadAll();
        final mergedArchives = CourseSemesterStore.mergeArchives(
          existingArchives,
          incomingArchives,
        );
        await CourseSemesterStore.replaceAll(mergedArchives);
      }
      if (data['countdowns'] is List) {
        final incomingCountdowns = [
          for (final row in data['countdowns'] as List)
            if (row is Map)
              CountdownItem.fromJson(Map<String, dynamic>.from(row)),
        ].where((c) => c.id.isNotEmpty).toList();
        final existingCountdowns = await CountdownStore.loadAll();
        final mergedCountdowns =
            CountdownStore.merge(existingCountdowns, incomingCountdowns);
        await CountdownStore.replaceAll(mergedCountdowns);
      }
      if (data['holidayPrefs'] is Map) {
        final incomingHoliday = HolidayPreferences.fromJson(
          Map<String, dynamic>.from(data['holidayPrefs'] as Map),
        );
        final mergedHoliday =
            HolidayPreferences.merge(_holidayPrefs, incomingHoliday);
        await HolidayPrefsStore.save(mergedHoliday, _prefs);
      }
      await _reloadFromDb(rescheduleReminders: true);
      notifyListeners();
      _scheduleAutoSync();
      final n = tasks.length, m = backup.files.length;
      if (restoredCourses.isNotEmpty) {
        return tr(
          '已恢复 $n 条任务、$m 个附件文件和 ${restoredCourses.length} 条课程',
          'Restored $n tasks, $m files, and ${restoredCourses.length} courses',
        );
      }
      return tr('已恢复 $n 条任务和 $m 个附件文件', 'Restored $n tasks and $m files');
    } finally {
      _restoring = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    language.removeListener(_refreshWidget);
    for (final t in _recent.values) {
      t.cancel();
    }
    for (final timer in _completionTimers.values) {
      timer.cancel();
    }
    _completionTimers.clear();
    _autoSyncDebounce?.cancel();
    _periodicSyncTimer?.cancel();
    unawaited(_localApi?.stop());
    _localApi = null;
    if (ReminderService.instance.onWindowsAlarm == onAlarm) {
      ReminderService.instance.onWindowsAlarm = null;
    }
    ReminderService.instance.dispose();
    syncChanges.dispose();
    theme.dispose();
    super.dispose();
  }
}
