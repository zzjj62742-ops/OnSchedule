import '../language.dart';
import 'custom_repeat.dart';

enum TaskPriority {
  none(0, '无优先级', 'None', 0xFF9E9E9E),
  low(1, '低', 'Low', 0xFF4772FA),
  medium(2, '中', 'Medium', 0xFFFFA000),
  high(3, '高', 'High', 0xFFE53935);

  final int value;
  final String zh, en;
  String get label => tr(zh, en);
  final int colorValue;

  const TaskPriority(this.value, this.zh, this.en, this.colorValue);

  static TaskPriority fromValue(int value) {
    return TaskPriority.values.firstWhere(
      (e) => e.value == value,
      orElse: () => TaskPriority.none,
    );
  }
}

enum RepeatRule {
  none('none', '不重复', 'Never'),
  daily('daily', '每天', 'Daily'),
  weekdays('weekdays', '每个工作日', 'Weekdays'),
  weekly('weekly', '每周', 'Weekly'),
  monthly('monthly', '每月', 'Monthly'),
  yearly('yearly', '每年', 'Yearly'),
  custom('custom', '自定义重复', 'Custom');

  final String code;
  final String zh, en;
  String get label => tr(zh, en);

  const RepeatRule(this.code, this.zh, this.en);

  static RepeatRule fromCode(String? code) {
    return RepeatRule.values.firstWhere(
      (e) => e.code == code,
      orElse: () => RepeatRule.none,
    );
  }

  DateTime? nextOccurrence(DateTime base) {
    final date = base.isUtc ? DateTime.utc : DateTime.new;
    DateTime shifted(int days) => date(
        base.year,
        base.month,
        base.day + days,
        base.hour,
        base.minute,
        base.second,
        base.millisecond,
        base.microsecond);
    switch (this) {
      case RepeatRule.none:
        return null;
      case RepeatRule.daily:
        return shifted(1);
      case RepeatRule.weekdays:
        var days = 1;
        var next = shifted(days);
        while (next.weekday == DateTime.saturday ||
            next.weekday == DateTime.sunday) {
          next = shifted(++days);
        }
        return next;
      case RepeatRule.weekly:
        return shifted(7);
      case RepeatRule.monthly:
        final nextMonth = base.month == 12 ? 1 : base.month + 1;
        final nextYear = base.month == 12 ? base.year + 1 : base.year;
        final maxDay = date(nextYear, nextMonth + 1, 0).day;
        final day = base.day > maxDay ? maxDay : base.day;
        return date(
          nextYear,
          nextMonth,
          day,
          base.hour,
          base.minute,
          base.second,
          base.millisecond,
          base.microsecond,
        );
      case RepeatRule.yearly:
        final nextYear = base.year + 1;
        final maxDay = date(nextYear, base.month + 1, 0).day;
        final day = base.day > maxDay ? maxDay : base.day;
        return date(
          nextYear,
          base.month,
          day,
          base.hour,
          base.minute,
          base.second,
          base.millisecond,
          base.microsecond,
        );
      case RepeatRule.custom:
        return null;
    }
  }
}

class TaskItem {
  final String id;
  final String listId;
  final String title;
  final String notes;
  final TaskPriority priority;
  final DateTime? dueDate;
  final DateTime? reminderAt;
  final RepeatRule repeatRule;
  final String? repeatCustom;
  final bool isCompleted;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isPinned;
  final bool isFixed;
  final bool isTrashed;
  final bool isDeleted;

  const TaskItem({
    required this.id,
    required this.listId,
    required this.title,
    this.notes = '',
    this.priority = TaskPriority.none,
    this.dueDate,
    this.reminderAt,
    this.repeatRule = RepeatRule.none,
    this.repeatCustom,
    this.isCompleted = false,
    this.completedAt,
    required this.createdAt,
    required this.updatedAt,
    this.isPinned = false,
    this.isFixed = false,
    this.isTrashed = false,
    this.isDeleted = false,
  });

  bool get isOverdue {
    if (isCompleted || dueDate == null) return false;
    final now = DateTime.now();
    return dueDate!.toLocal().isBefore(now);
  }

  bool get isDueToday {
    if (dueDate == null) return false;
    final local = dueDate!.toLocal();
    final now = DateTime.now();
    return local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
  }

  String get repeatDisplayLabel {
    if (repeatRule == RepeatRule.custom) {
      return CustomRepeatSpec.parse(repeatCustom)?.label ?? repeatRule.label;
    }
    return repeatRule.label;
  }

  DateTime? nextRepeatOccurrence(DateTime base) {
    if (repeatRule == RepeatRule.custom) {
      return CustomRepeatSpec.parse(repeatCustom)?.nextOccurrence(base);
    }
    return repeatRule.nextOccurrence(base);
  }

  TaskItem copyWith({
    String? id,
    String? listId,
    String? title,
    String? notes,
    TaskPriority? priority,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? reminderAt,
    bool clearReminderAt = false,
    RepeatRule? repeatRule,
    String? repeatCustom,
    bool clearRepeatCustom = false,
    bool? isCompleted,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isPinned,
    bool? isFixed,
    bool? isTrashed,
    bool? isDeleted,
  }) {
    return TaskItem(
      id: id ?? this.id,
      listId: listId ?? this.listId,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      priority: priority ?? this.priority,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      reminderAt: clearReminderAt ? null : (reminderAt ?? this.reminderAt),
      repeatRule: repeatRule ?? this.repeatRule,
      repeatCustom:
          clearRepeatCustom ? null : (repeatCustom ?? this.repeatCustom),
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isPinned: isPinned ?? this.isPinned,
      isFixed: isFixed ?? this.isFixed,
      isTrashed: isTrashed ?? this.isTrashed,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'list_id': listId,
      'title': title,
      'notes': notes,
      'priority': priority.value,
      'due_date': dueDate?.toUtc().millisecondsSinceEpoch,
      'reminder_at': reminderAt?.toUtc().millisecondsSinceEpoch,
      'repeat_rule': repeatRule.code,
      'repeat_custom': repeatCustom,
      'is_completed': isCompleted ? 1 : 0,
      'completed_at': completedAt?.toUtc().millisecondsSinceEpoch,
      'created_at': createdAt.toUtc().millisecondsSinceEpoch,
      'updated_at': updatedAt.toUtc().millisecondsSinceEpoch,
      'is_pinned': isPinned ? 1 : 0,
      'is_fixed': isFixed ? 1 : 0,
      'is_trashed': isTrashed ? 1 : 0,
      'is_deleted': isDeleted ? 1 : 0,
    };
  }

  factory TaskItem.fromMap(Map<String, dynamic> map) {
    return TaskItem(
      id: map['id'] as String,
      listId: map['list_id'] as String,
      title: map['title'] as String,
      notes: map['notes'] as String? ?? '',
      priority: TaskPriority.fromValue(map['priority'] as int? ?? 0),
      dueDate: map['due_date'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              map['due_date'] as int,
              isUtc: true,
            )
          : null,
      reminderAt: map['reminder_at'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              map['reminder_at'] as int,
              isUtc: true,
            )
          : null,
      repeatRule: RepeatRule.fromCode(map['repeat_rule'] as String?),
      repeatCustom: map['repeat_custom'] as String?,
      isCompleted: (map['is_completed'] as int? ?? 0) == 1,
      completedAt: map['completed_at'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              map['completed_at'] as int,
              isUtc: true,
            )
          : null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        map['created_at'] as int,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        map['updated_at'] as int,
        isUtc: true,
      ),
      isPinned: (map['is_pinned'] as int? ?? 0) == 1,
      isFixed: (map['is_fixed'] as int? ?? 0) == 1,
      isTrashed: (map['is_trashed'] as int? ?? 0) == 1,
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'listId': listId,
        'title': title,
        'notes': notes,
        'priority': priority.value,
        'dueDate': dueDate?.toUtc().millisecondsSinceEpoch,
        'reminderAt': reminderAt?.toUtc().millisecondsSinceEpoch,
        'repeatRule': repeatRule.code,
        if (repeatCustom != null && repeatCustom!.isNotEmpty)
          'repeatCustom': repeatCustom,
        'isCompleted': isCompleted,
        'completedAt': completedAt?.toUtc().millisecondsSinceEpoch,
        'createdAt': createdAt.toUtc().millisecondsSinceEpoch,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
        'isPinned': isPinned,
        'isFixed': isFixed,
        'isTrashed': isTrashed,
        'isDeleted': isDeleted,
      };

  factory TaskItem.fromJson(Map<String, dynamic> json) {
    return TaskItem(
      id: json['id'] as String,
      listId: json['listId'] as String? ?? 'inbox',
      title: json['title'] as String,
      notes: json['notes'] as String? ?? '',
      priority: TaskPriority.fromValue(json['priority'] as int? ?? 0),
      dueDate: json['dueDate'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              json['dueDate'] as int,
              isUtc: true,
            )
          : null,
      reminderAt: json['reminderAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              json['reminderAt'] as int,
              isUtc: true,
            )
          : null,
      repeatRule: RepeatRule.fromCode(json['repeatRule'] as String?),
      repeatCustom: json['repeatCustom'] as String?,
      isCompleted: json['isCompleted'] as bool? ?? false,
      completedAt: json['completedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              json['completedAt'] as int,
              isUtc: true,
            )
          : null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        json['createdAt'] as int,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        json['updatedAt'] as int,
        isUtc: true,
      ),
      isPinned: json['isPinned'] as bool? ?? false,
      isFixed: json['isFixed'] as bool? ?? false,
      isTrashed: json['isTrashed'] as bool? ?? false,
      isDeleted: json['isDeleted'] as bool? ?? false,
    );
  }
}
