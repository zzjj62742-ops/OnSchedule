import '../language.dart';
import 'package:flutter/material.dart';

class TaskList {
  final String id;
  final String name;
  final int colorValue;
  final int sortOrder;
  final DateTime updatedAt;
  final bool isDeleted;

  const TaskList({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.sortOrder,
    required this.updatedAt,
    this.isDeleted = false,
  });

  static const String inboxId = 'inbox';

  String get displayName => id == inboxId ? tr('默认清单', 'Default list') : name;
  static Color neutral(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? const Color(0xffaeb5c4)
          : const Color(0xff606775);
  Color tint(BuildContext context) =>
      id == inboxId || colorValue == 0 ? neutral(context) : Color(colorValue);
  Color get color => colorValue == 0 || id == inboxId
      ? const Color(0xff808794)
      : Color(colorValue);

  TaskList copyWith({
    String? id,
    String? name,
    int? colorValue,
    int? sortOrder,
    DateTime? updatedAt,
    bool? isDeleted,
  }) {
    return TaskList(
      id: id ?? this.id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      sortOrder: sortOrder ?? this.sortOrder,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'color_value': colorValue,
      'sort_order': sortOrder,
      'updated_at': updatedAt.toUtc().millisecondsSinceEpoch,
      'is_deleted': isDeleted ? 1 : 0,
    };
  }

  factory TaskList.fromMap(Map<String, dynamic> map) {
    return TaskList(
      id: map['id'] as String,
      name: map['name'] as String,
      colorValue: map['color_value'] as int,
      sortOrder: map['sort_order'] as int? ?? 0,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        map['updated_at'] as int,
        isUtc: true,
      ),
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorValue': colorValue,
        'sortOrder': sortOrder,
        'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
        'isDeleted': isDeleted,
      };

  factory TaskList.fromJson(Map<String, dynamic> json) {
    return TaskList(
      id: json['id'] as String,
      name: json['name'] as String,
      colorValue: json['colorValue'] as int? ?? 0,
      sortOrder: json['sortOrder'] as int? ?? 0,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        json['updatedAt'] as int,
        isUtc: true,
      ),
      isDeleted: json['isDeleted'] as bool? ?? false,
    );
  }
}
