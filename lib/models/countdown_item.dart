class CountdownItem {
  final String id;
  final String title;
  final DateTime targetDate; // local calendar date
  final String emoji;
  final int colorValue;
  final bool repeatYearly;
  final bool isPinned;
  final String notes;
  final DateTime updatedAt;
  final bool isDeleted;

  const CountdownItem({
    required this.id,
    required this.title,
    required this.targetDate,
    this.emoji = '📅',
    this.colorValue = 0xFF4772FA,
    this.repeatYearly = false,
    this.isPinned = false,
    this.notes = '',
    required this.updatedAt,
    this.isDeleted = false,
  });

  static const List<String> emojiPresets = [
    '🧧',
    '🎂',
    '🎓',
    '✈️',
    '❤️',
    '🎯',
    '📅',
    '🎉',
    '📚',
    '🏆',
  ];

  static const List<int> colorPalette = [
    0xFF4772FA,
    0xFFE55353,
    0xFFF0A500,
    0xFF2E9E6B,
    0xFF7B5EA7,
    0xFFD97736,
    0xFF2E8B7A,
    0xFFC25975,
  ];

  static int _daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  DateTime effectiveTargetDate(DateTime now) {
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    if (!repeatYearly) {
      return DateTime(targetDate.year, targetDate.month, targetDate.day);
    }
    final thisYearDay =
        targetDate.day.clamp(1, _daysInMonth(today.year, targetDate.month));
    final thisYear = DateTime(today.year, targetDate.month, thisYearDay);
    if (!thisYear.isBefore(today)) return thisYear;
    final nextYear = today.year + 1;
    final nextYearDay =
        targetDate.day.clamp(1, _daysInMonth(nextYear, targetDate.month));
    return DateTime(nextYear, targetDate.month, nextYearDay);
  }

  /// Positive = days remaining, 0 = today, negative = days elapsed.
  int daysDelta(DateTime now) {
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    return effectiveTargetDate(localNow).difference(today).inDays;
  }

  String get dateLabel =>
      '${targetDate.year.toString().padLeft(4, '0')}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}';

  CountdownItem copyWith({
    String? id,
    String? title,
    DateTime? targetDate,
    String? emoji,
    int? colorValue,
    bool? repeatYearly,
    bool? isPinned,
    String? notes,
    DateTime? updatedAt,
    bool? isDeleted,
  }) =>
      CountdownItem(
        id: id ?? this.id,
        title: title ?? this.title,
        targetDate: targetDate ?? this.targetDate,
        emoji: emoji ?? this.emoji,
        colorValue: colorValue ?? this.colorValue,
        repeatYearly: repeatYearly ?? this.repeatYearly,
        isPinned: isPinned ?? this.isPinned,
        notes: notes ?? this.notes,
        updatedAt: updatedAt ?? this.updatedAt,
        isDeleted: isDeleted ?? this.isDeleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'targetDate': dateLabel,
        'emoji': emoji,
        'colorValue': colorValue,
        'repeatYearly': repeatYearly,
        'isPinned': isPinned,
        'notes': notes,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
        'isDeleted': isDeleted,
      };

  factory CountdownItem.fromJson(Map<String, dynamic> json) {
    DateTime target = DateTime.now();
    final rawDate = json['targetDate'] as String? ?? '';
    final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(rawDate);
    if (m != null) {
      target = DateTime(
        int.parse(m.group(1)!),
        int.parse(m.group(2)!),
        int.parse(m.group(3)!),
      );
    } else {
      target = DateTime(target.year, target.month, target.day);
    }
    return CountdownItem(
      id: (json['id'] as String? ?? '').trim(),
      title: (json['title'] as String? ?? '').trim(),
      targetDate: target,
      emoji: (json['emoji'] as String? ?? '📅').trim().isEmpty
          ? '📅'
          : (json['emoji'] as String).trim(),
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF4772FA,
      repeatYearly: json['repeatYearly'] == true,
      isPinned: json['isPinned'] == true,
      notes: (json['notes'] as String? ?? '').trim(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      isDeleted: json['isDeleted'] == true,
    );
  }
}
