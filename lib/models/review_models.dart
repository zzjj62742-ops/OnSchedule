class MoodOption {
  final String emoji;
  final String labelZh;
  final String labelEn;

  const MoodOption(this.emoji, this.labelZh, this.labelEn);
}

const List<MoodOption> kMoodOptions = [
  MoodOption('😄', '顺畅', 'Great'),
  MoodOption('😌', '平静', 'Calm'),
  MoodOption('🙂', '充实', 'Good'),
  MoodOption('😮‍💨', '疲惫', 'Tired'),
  MoodOption('🫠', '放空', 'Low'),
  MoodOption('🔥', '高效', 'Fired up'),
];

class MoodCheckIn {
  final String date; // local 'YYYY-MM-DD'
  final String emoji;
  final DateTime updatedAt;

  const MoodCheckIn({
    required this.date,
    required this.emoji,
    required this.updatedAt,
  });

  static String dateKey(DateTime d) {
    final local = d.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> toJson() => {
        'date': date,
        'emoji': emoji,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
      };

  factory MoodCheckIn.fromJson(Map<String, dynamic> json) => MoodCheckIn(
        date: (json['date'] as String? ?? '').trim(),
        emoji: (json['emoji'] as String? ?? '🙂').trim(),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['updatedAt'] as num?)?.toInt() ?? 0,
          isUtc: true,
        ),
      );

  static List<MoodCheckIn> merge(
    List<MoodCheckIn> local,
    List<MoodCheckIn> remote,
  ) {
    final map = <String, MoodCheckIn>{};
    for (final m in local) {
      if (m.date.isNotEmpty) map[m.date] = m;
    }
    for (final r in remote) {
      if (r.date.isEmpty) continue;
      final existing = map[r.date];
      if (existing == null || r.updatedAt.isAfter(existing.updatedAt)) {
        map[r.date] = r;
      }
    }
    final out = map.values.toList()..sort((a, b) => b.date.compareTo(a.date));
    return out;
  }
}
