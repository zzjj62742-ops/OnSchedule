import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/countdown_item.dart';

class CountdownStore {
  CountdownStore._();

  static const String _kCountdownsKey = 'countdown_items_v1';

  static Future<List<CountdownItem>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCountdownsKey);
      if (raw == null || raw.isEmpty) return <CountdownItem>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <CountdownItem>[];
      return decoded
          .whereType<Map>()
          .map((e) => CountdownItem.fromJson(Map<String, dynamic>.from(e)))
          .where((c) => c.id.isNotEmpty)
          .toList();
    } catch (_) {
      return <CountdownItem>[];
    }
  }

  static Future<void> replaceAll(List<CountdownItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kCountdownsKey,
      jsonEncode(items.map((c) => c.toJson()).toList()),
    );
  }

  static List<CountdownItem> merge(
    List<CountdownItem> local,
    List<CountdownItem> remote,
  ) {
    final byId = <String, CountdownItem>{};
    for (final item in local) {
      if (item.id.isNotEmpty) byId[item.id] = item;
    }
    for (final item in remote) {
      if (item.id.isEmpty) continue;
      final existing = byId[item.id];
      if (existing == null || item.updatedAt.isAfter(existing.updatedAt)) {
        byId[item.id] = item;
      }
    }
    return byId.values.toList();
  }
}
