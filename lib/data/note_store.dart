import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/note_item.dart';

class NoteStore {
  NoteStore._();

  static const String _notesKey = 'notes_v1';
  static const String _categoriesKey = 'note_categories_v1';

  static Future<List<NoteItem>> loadAllNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(NoteItem.fromJson)
            .where((n) => n.id.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> replaceAllNotes(List<NoteItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _notesKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  static Future<List<NoteCategory>> loadAllCategories() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_categoriesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(NoteCategory.fromJson)
            .where((c) => c.id.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> replaceAllCategories(List<NoteCategory> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _categoriesKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }
}
