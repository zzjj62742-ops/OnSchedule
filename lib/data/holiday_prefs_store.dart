import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/holiday_engine.dart';

class HolidayPrefsStore {
  HolidayPrefsStore._();

  static const String _kPrefsKey = 'holiday_prefs_v3';
  static const String _kLegacyPublicKey = 'countdown_show_public_holidays_v1';
  static const String _kLegacyImportantKey =
      'countdown_show_important_festivals_v1';

  static Future<HolidayPreferences> load([SharedPreferences? instance]) async {
    try {
      final prefs = instance ?? await SharedPreferences.getInstance();
      final raw = prefs.getString(_kPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return HolidayPreferences.fromJson(
            Map<String, dynamic>.from(decoded),
          );
        }
      }
      final legacyPublic = prefs.getBool(_kLegacyPublicKey) ?? false;
      final legacyImportant = prefs.getBool(_kLegacyImportantKey) ?? false;
      if (legacyPublic || legacyImportant) {
        return HolidayPreferences(
          showPublicHolidays: legacyPublic,
          showCommonFestivals: legacyImportant,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(1, isUtc: true),
        );
      }
      return HolidayPreferences.defaults();
    } catch (_) {
      return HolidayPreferences.defaults();
    }
  }

  static Future<void> save(
    HolidayPreferences value, [
    SharedPreferences? instance,
  ]) async {
    final prefs = instance ?? await SharedPreferences.getInstance();
    await prefs.setString(_kPrefsKey, jsonEncode(value.toJson()));
    await prefs.setBool(_kLegacyPublicKey, value.showPublicHolidays);
    await prefs.setBool(_kLegacyImportantKey, value.showCommonFestivals);
  }
}
