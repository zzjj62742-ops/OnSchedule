import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/focus_session.dart';

class FocusStatsStore {
  FocusStatsStore._();

  static const String _key = 'focus_sessions_v1';

  static Future<List<FocusSessionRecord>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(FocusSessionRecord.fromJson)
            .where((s) => s.id.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<void> replaceAll(List<FocusSessionRecord> items) async {
    final sorted = [...items]
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final capped = sorted.length > 500 ? sorted.sublist(0, 500) : sorted;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(capped.map((e) => e.toJson()).toList()),
    );
  }
}
