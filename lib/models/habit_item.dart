class HabitItem {
  final String id;
  final String title;
  final String emoji;
  final double? colorHue;
  final Set<String> checkIns; // local 'YYYY-MM-DD'
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isDeleted;

  const HabitItem({
    required this.id,
    required this.title,
    this.emoji = '✨',
    this.colorHue,
    this.checkIns = const {},
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = false,
  });

  static const List<String> emojiPresets = [
    '✨', '💧', '🏃', '📖', '😴', '🧘', '🍎', '💪', '🎯', '📝', '🎵', '🌱',
  ];

  static String dateKey(DateTime d) {
    final local = d.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  bool isCheckedOn(DateTime d) => checkIns.contains(dateKey(d));

  HabitItem toggleDate(DateTime d, DateTime nowUtc) {
    final key = dateKey(d);
    final next = Set<String>.from(checkIns);
    if (!next.remove(key)) {
      next.add(key);
    }
    return copyWith(checkIns: next, updatedAt: nowUtc);
  }

  int currentStreak(DateTime now) {
    final local = now.toLocal();
    var cursor = DateTime(local.year, local.month, local.day);
    if (!checkIns.contains(dateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var count = 0;
    while (checkIns.contains(dateKey(cursor))) {
      count++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }

  int get bestStreak {
    if (checkIns.isEmpty) return 0;
    final days = <DateTime>[];
    for (final k in checkIns) {
      final parts = k.split('-');
      if (parts.length != 3) continue;
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y != null && m != null && d != null) {
        days.add(DateTime(y, m, d));
      }
    }
    if (days.isEmpty) return 0;
    days.sort();
    var best = 1;
    var run = 1;
    for (var i = 1; i < days.length; i++) {
      final diff = days[i].difference(days[i - 1]).inDays;
      if (diff == 1) {
        run++;
        if (run > best) best = run;
      } else if (diff > 1) {
        run = 1;
      }
    }
    return best;
  }

  int monthCheckCount(int year, int month) {
    final prefix = '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-';
    return checkIns.where((k) => k.startsWith(prefix)).length;
  }

  List<bool> currentWeekChecks(DateTime now) {
    final local = now.toLocal();
    final today = DateTime(local.year, local.month, local.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return [
      for (var i = 0; i < 7; i++)
        checkIns.contains(dateKey(monday.add(Duration(days: i)))),
    ];
  }

  HabitItem copyWith({
    String? id,
    String? title,
    String? emoji,
    double? colorHue,
    bool clearColorHue = false,
    Set<String>? checkIns,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
  }) =>
      HabitItem(
        id: id ?? this.id,
        title: title ?? this.title,
        emoji: emoji ?? this.emoji,
        colorHue: clearColorHue ? null : (colorHue ?? this.colorHue),
        checkIns: checkIns ?? this.checkIns,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        isDeleted: isDeleted ?? this.isDeleted,
      );

  Map<String, dynamic> toJson() {
    final sortedChecks = checkIns.toList()..sort();
    return {
      'id': id,
      'title': title,
      'emoji': emoji,
      if (colorHue != null) 'colorHue': colorHue,
      'checkIns': sortedChecks,
      'createdAt': createdAt.toUtc().millisecondsSinceEpoch,
      'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
      'isDeleted': isDeleted,
    };
  }

  factory HabitItem.fromJson(Map<String, dynamic> json) {
    final rawChecks = json['checkIns'];
    final checks = <String>{};
    if (rawChecks is List) {
      for (final c in rawChecks) {
        final s = c.toString().trim();
        if (s.isNotEmpty) checks.add(s);
      }
    }
    return HabitItem(
      id: (json['id'] as String? ?? '').trim(),
      title: (json['title'] as String? ?? '').trim(),
      emoji: (json['emoji'] as String? ?? '✨').trim().isEmpty
          ? '✨'
          : (json['emoji'] as String).trim(),
      colorHue: (json['colorHue'] as num?)?.toDouble(),
      checkIns: checks,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (json['createdAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      isDeleted: json['isDeleted'] == true,
    );
  }

  static List<HabitItem> merge(List<HabitItem> local, List<HabitItem> remote) {
    final map = <String, HabitItem>{};
    for (final h in local) {
      if (h.id.isNotEmpty) map[h.id] = h;
    }
    for (final r in remote) {
      if (r.id.isEmpty) continue;
      final existing = map[r.id];
      if (existing == null) {
        map[r.id] = r;
        continue;
      }
      final winner = r.updatedAt.isAfter(existing.updatedAt) ? r : existing;
      if (winner.isDeleted) {
        map[r.id] = winner;
      } else {
        map[r.id] = winner.copyWith(
          checkIns: {...existing.checkIns, ...r.checkIns},
        );
      }
    }
    return map.values.toList();
  }
}
