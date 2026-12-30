class NoteCategory {
  final String id;
  final String name;
  final DateTime updatedAt;
  final bool isDeleted;

  const NoteCategory({
    required this.id,
    required this.name,
    required this.updatedAt,
    this.isDeleted = false,
  });

  NoteCategory copyWith({
    String? id,
    String? name,
    DateTime? updatedAt,
    bool? isDeleted,
  }) =>
      NoteCategory(
        id: id ?? this.id,
        name: name ?? this.name,
        updatedAt: updatedAt ?? this.updatedAt,
        isDeleted: isDeleted ?? this.isDeleted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
        'isDeleted': isDeleted,
      };

  factory NoteCategory.fromJson(Map<String, dynamic> json) => NoteCategory(
        id: (json['id'] as String? ?? '').trim(),
        name: (json['name'] as String? ?? '').trim(),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['updatedAt'] as num?)?.toInt() ?? 0,
          isUtc: true,
        ),
        isDeleted: json['isDeleted'] == true,
      );

  static List<NoteCategory> merge(
    List<NoteCategory> local,
    List<NoteCategory> remote,
  ) {
    final map = <String, NoteCategory>{};
    for (final c in local) {
      if (c.id.isNotEmpty) map[c.id] = c;
    }
    for (final r in remote) {
      if (r.id.isEmpty) continue;
      final existing = map[r.id];
      if (existing == null || r.updatedAt.isAfter(existing.updatedAt)) {
        map[r.id] = r;
      }
    }
    return map.values.toList();
  }
}

class NoteItem {
  final String id;
  final String title;
  final String content;
  final String? categoryId;
  final double? colorHue;
  final List<String> imageNames;
  final bool isPinned;
  final bool isTrashed;
  final bool isDeleted;
  final DateTime createdAt;
  final DateTime updatedAt;

  const NoteItem({
    required this.id,
    this.title = '',
    this.content = '',
    this.categoryId,
    this.colorHue,
    this.imageNames = const [],
    this.isPinned = false,
    this.isTrashed = false,
    this.isDeleted = false,
    required this.createdAt,
    required this.updatedAt,
  });

  static const List<double> huePresets = [
    42.0,  // soft amber/cream
    350.0, // soft rose
    215.0, // soft blue
    145.0, // soft green
    270.0, // soft lavender
    178.0, // soft teal
  ];

  NoteItem copyWith({
    String? id,
    String? title,
    String? content,
    String? categoryId,
    bool clearCategory = false,
    double? colorHue,
    bool clearColorHue = false,
    List<String>? imageNames,
    bool? isPinned,
    bool? isTrashed,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      NoteItem(
        id: id ?? this.id,
        title: title ?? this.title,
        content: content ?? this.content,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        colorHue: clearColorHue ? null : (colorHue ?? this.colorHue),
        imageNames: imageNames ?? this.imageNames,
        isPinned: isPinned ?? this.isPinned,
        isTrashed: isTrashed ?? this.isTrashed,
        isDeleted: isDeleted ?? this.isDeleted,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        if (categoryId != null && categoryId!.isNotEmpty)
          'categoryId': categoryId,
        if (colorHue != null) 'colorHue': colorHue,
        if (imageNames.isNotEmpty) 'imageNames': imageNames,
        'isPinned': isPinned,
        'isTrashed': isTrashed,
        'isDeleted': isDeleted,
        'createdAt': createdAt.toUtc().millisecondsSinceEpoch,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
      };

  factory NoteItem.fromJson(Map<String, dynamic> json) {
    final rawImages = json['imageNames'];
    final images = <String>[];
    if (rawImages is List) {
      for (final img in rawImages) {
        final s = img.toString().trim();
        if (s.isNotEmpty) images.add(s);
      }
    }
    return NoteItem(
      id: (json['id'] as String? ?? '').trim(),
      title: (json['title'] as String? ?? ''),
      content: (json['content'] as String? ?? ''),
      categoryId: (json['categoryId'] as String?)?.trim().isEmpty == true
          ? null
          : (json['categoryId'] as String?)?.trim(),
      colorHue: (json['colorHue'] as num?)?.toDouble(),
      imageNames: images,
      isPinned: json['isPinned'] == true,
      isTrashed: json['isTrashed'] == true,
      isDeleted: json['isDeleted'] == true,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (json['createdAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
    );
  }

  static List<NoteItem> merge(List<NoteItem> local, List<NoteItem> remote) {
    final map = <String, NoteItem>{};
    for (final n in local) {
      if (n.id.isNotEmpty) map[n.id] = n;
    }
    for (final r in remote) {
      if (r.id.isEmpty) continue;
      final existing = map[r.id];
      if (existing == null || r.updatedAt.isAfter(existing.updatedAt)) {
        map[r.id] = r;
      }
    }
    return map.values.toList();
  }
}
