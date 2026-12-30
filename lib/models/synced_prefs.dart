class SyncedPrefs {
  final List<String>? enabledModuleNames;
  final bool taskConfettiEnabled;
  final bool calendarDefaultWeekly;
  final String matrixDefaultRange; // 'all' | 'today' | 'week'
  final int focusDurationSeconds;
  final int breakDurationSeconds;
  final bool autoStartBreak;
  final bool focusStopwatchDefault;
  final bool eveningCheckInEnabled;
  final bool periodicReviewEnabled;
  final int eveningReminderHour;
  final int eveningReminderMinute;
  final bool showTodayCoursesBanner;
  final bool habitReminderEnabled;
  final int habitReminderHour;
  final int habitReminderMinute;
  final bool noteTwoColumn;
  final DateTime updatedAt;

  const SyncedPrefs({
    this.enabledModuleNames,
    this.taskConfettiEnabled = true,
    this.calendarDefaultWeekly = false,
    this.matrixDefaultRange = 'all',
    this.focusDurationSeconds = 1500,
    this.breakDurationSeconds = 300,
    this.autoStartBreak = false,
    this.focusStopwatchDefault = false,
    this.eveningCheckInEnabled = true,
    this.periodicReviewEnabled = true,
    this.eveningReminderHour = 22,
    this.eveningReminderMinute = 0,
    this.showTodayCoursesBanner = true,
    this.habitReminderEnabled = false,
    this.habitReminderHour = 21,
    this.habitReminderMinute = 0,
    this.noteTwoColumn = true,
    required this.updatedAt,
  });

  factory SyncedPrefs.defaults() => SyncedPrefs(
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

  bool get isDefaultUntouched => updatedAt.millisecondsSinceEpoch == 0;

  SyncedPrefs copyWith({
    List<String>? enabledModuleNames,
    bool clearEnabledModuleNames = false,
    bool? taskConfettiEnabled,
    bool? calendarDefaultWeekly,
    String? matrixDefaultRange,
    int? focusDurationSeconds,
    int? breakDurationSeconds,
    bool? autoStartBreak,
    bool? focusStopwatchDefault,
    bool? eveningCheckInEnabled,
    bool? periodicReviewEnabled,
    int? eveningReminderHour,
    int? eveningReminderMinute,
    bool? showTodayCoursesBanner,
    bool? habitReminderEnabled,
    int? habitReminderHour,
    int? habitReminderMinute,
    bool? noteTwoColumn,
    DateTime? updatedAt,
  }) =>
      SyncedPrefs(
        enabledModuleNames: clearEnabledModuleNames
            ? null
            : (enabledModuleNames ?? this.enabledModuleNames),
        taskConfettiEnabled: taskConfettiEnabled ?? this.taskConfettiEnabled,
        calendarDefaultWeekly:
            calendarDefaultWeekly ?? this.calendarDefaultWeekly,
        matrixDefaultRange: matrixDefaultRange ?? this.matrixDefaultRange,
        focusDurationSeconds: focusDurationSeconds ?? this.focusDurationSeconds,
        breakDurationSeconds: breakDurationSeconds ?? this.breakDurationSeconds,
        autoStartBreak: autoStartBreak ?? this.autoStartBreak,
        focusStopwatchDefault:
            focusStopwatchDefault ?? this.focusStopwatchDefault,
        eveningCheckInEnabled:
            eveningCheckInEnabled ?? this.eveningCheckInEnabled,
        periodicReviewEnabled:
            periodicReviewEnabled ?? this.periodicReviewEnabled,
        eveningReminderHour: eveningReminderHour ?? this.eveningReminderHour,
        eveningReminderMinute:
            eveningReminderMinute ?? this.eveningReminderMinute,
        showTodayCoursesBanner:
            showTodayCoursesBanner ?? this.showTodayCoursesBanner,
        habitReminderEnabled: habitReminderEnabled ?? this.habitReminderEnabled,
        habitReminderHour: habitReminderHour ?? this.habitReminderHour,
        habitReminderMinute: habitReminderMinute ?? this.habitReminderMinute,
        noteTwoColumn: noteTwoColumn ?? this.noteTwoColumn,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        if (enabledModuleNames != null)
          'enabledModuleNames': enabledModuleNames,
        'taskConfettiEnabled': taskConfettiEnabled,
        'calendarDefaultWeekly': calendarDefaultWeekly,
        'matrixDefaultRange': matrixDefaultRange,
        'focusDurationSeconds': focusDurationSeconds,
        'breakDurationSeconds': breakDurationSeconds,
        'autoStartBreak': autoStartBreak,
        'focusStopwatchDefault': focusStopwatchDefault,
        'eveningCheckInEnabled': eveningCheckInEnabled,
        'periodicReviewEnabled': periodicReviewEnabled,
        'eveningReminderHour': eveningReminderHour,
        'eveningReminderMinute': eveningReminderMinute,
        'showTodayCoursesBanner': showTodayCoursesBanner,
        'habitReminderEnabled': habitReminderEnabled,
        'habitReminderHour': habitReminderHour,
        'habitReminderMinute': habitReminderMinute,
        'noteTwoColumn': noteTwoColumn,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
      };

  factory SyncedPrefs.fromJson(Map<String, dynamic> json) {
    final rawMods = json['enabledModuleNames'];
    final mods = rawMods is List
        ? rawMods.whereType<String>().toList()
        : null;
    final range = json['matrixDefaultRange'] as String? ?? 'all';
    final safeRange =
        (range == 'today' || range == 'week' || range == 'all') ? range : 'all';
    final focusSec = (json['focusDurationSeconds'] as int? ?? 1500)
        .clamp(60, 10800);
    final breakSec = (json['breakDurationSeconds'] as int? ?? 300)
        .clamp(60, 3600);
    return SyncedPrefs(
      enabledModuleNames: mods,
      taskConfettiEnabled: json['taskConfettiEnabled'] as bool? ?? true,
      calendarDefaultWeekly: json['calendarDefaultWeekly'] as bool? ?? false,
      matrixDefaultRange: safeRange,
      focusDurationSeconds: focusSec,
      breakDurationSeconds: breakSec,
      autoStartBreak: json['autoStartBreak'] as bool? ?? false,
      focusStopwatchDefault: json['focusStopwatchDefault'] as bool? ?? false,
      eveningCheckInEnabled: json['eveningCheckInEnabled'] as bool? ?? true,
      periodicReviewEnabled: json['periodicReviewEnabled'] as bool? ?? true,
      eveningReminderHour:
          (json['eveningReminderHour'] as int? ?? 22).clamp(0, 23),
      eveningReminderMinute:
          (json['eveningReminderMinute'] as int? ?? 0).clamp(0, 59),
      showTodayCoursesBanner: json['showTodayCoursesBanner'] as bool? ?? true,
      habitReminderEnabled: json['habitReminderEnabled'] as bool? ?? false,
      habitReminderHour:
          (json['habitReminderHour'] as int? ?? 21).clamp(0, 23),
      habitReminderMinute:
          (json['habitReminderMinute'] as int? ?? 0).clamp(0, 59),
      noteTwoColumn: json['noteTwoColumn'] as bool? ?? true,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        json['updatedAt'] as int? ?? 0,
        isUtc: true,
      ),
    );
  }
}
