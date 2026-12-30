import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/habit_item.dart';

class HabitStore {
  HabitStore._();

  static const String _key = 'habits_v1';

  static Future<List<HabitItem>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(HabitItem.fromJson)
            .where((h) => h.id.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> replaceAll(List<HabitItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }
}
