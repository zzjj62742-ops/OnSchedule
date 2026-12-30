import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/synced_prefs.dart';

class SyncedPrefsStore {
  SyncedPrefsStore._();

  static const String _key = 'synced_user_prefs_v1';

  static Future<SyncedPrefs> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return SyncedPrefs.defaults();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return SyncedPrefs.fromJson(decoded);
      }
    } catch (_) {}
    return SyncedPrefs.defaults();
  }

  static Future<void> save(SyncedPrefs value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(value.toJson()));
  }
}
