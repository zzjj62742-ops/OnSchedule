class FocusSessionRecord {
  final String id;
  final String? taskId;
  final String taskTitle;
  final DateTime startedAt;
  final int durationSeconds;
  final String mode; // 'countdown' | 'stopwatch'
  final DateTime updatedAt;

  const FocusSessionRecord({
    required this.id,
    this.taskId,
    required this.taskTitle,
    required this.startedAt,
    required this.durationSeconds,
    this.mode = 'countdown',
    required this.updatedAt,
  });

  int get minutes => (durationSeconds / 60).round();

  Map<String, dynamic> toJson() => {
        'id': id,
        if (taskId != null && taskId!.isNotEmpty) 'taskId': taskId,
        'taskTitle': taskTitle,
        'startedAt': startedAt.toUtc().millisecondsSinceEpoch,
        'durationSeconds': durationSeconds,
        'mode': mode,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
      };

  factory FocusSessionRecord.fromJson(Map<String, dynamic> json) =>
      FocusSessionRecord(
        id: (json['id'] as String? ?? '').trim(),
        taskId: json['taskId'] as String?,
        taskTitle: (json['taskTitle'] as String? ?? '自由专注').trim(),
        startedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['startedAt'] as num?)?.toInt() ?? 0,
          isUtc: true,
        ),
        durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
        mode: json['mode'] as String? ?? 'countdown',
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['updatedAt'] as num?)?.toInt() ?? 0,
          isUtc: true,
        ),
      );

  static List<FocusSessionRecord> merge(
    List<FocusSessionRecord> local,
    List<FocusSessionRecord> remote,
  ) {
    final map = <String, FocusSessionRecord>{};
    for (final s in local) {
      if (s.id.isNotEmpty) map[s.id] = s;
    }
    for (final s in remote) {
      if (s.id.isEmpty) continue;
      final existing = map[s.id];
      if (existing == null || s.updatedAt.isAfter(existing.updatedAt)) {
        map[s.id] = s;
      }
    }
    final list = map.values.toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return list.length > 500 ? list.sublist(0, 500) : list;
  }
}
