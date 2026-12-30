import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/review_models.dart';

class ReviewStore {
  ReviewStore._();

  static const String _key = 'mood_checkins_v1';

  static Future<List<MoodCheckIn>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(MoodCheckIn.fromJson)
            .where((m) => m.date.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> replaceAll(List<MoodCheckIn> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }
}
