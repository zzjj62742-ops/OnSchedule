import 'package:onschedule/language.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/task_item.dart';
import 'settings_service.dart';

class SyncHistory {
  SyncHistory(this.prefs, WebDavConfig config)
      : scope = sha256
            .convert(utf8.encode(jsonEncode(
                [config.serverUrl, config.username, config.remoteFolder])))
            .toString();
  final SharedPreferences prefs;
  final String scope;
  String get _base => 'base_$scope';
  bool get hasCheckpoint => prefs.containsKey(_base);
  String get _versions => 'versions_$scope';
  String get _events => 'events_$scope';

  List<String> get events => prefs.getStringList(_events) ?? [];
  List<TaskItem> get versions => (prefs.getStringList(_versions) ?? [])
      .map((v) => TaskItem.fromJson(jsonDecode(v)))
      .toList();

  Future<void> log(String message) async {
    final stamp = DateTime.now().toString().substring(0, 19);
    await prefs.setStringList(
        _events, ['$stamp  $message', ...events].take(30).toList());
  }

  String _hash(TaskItem task) {
    final data = task.toJson()..remove('updatedAt');
    return sha256.convert(utf8.encode(jsonEncode(data))).toString();
  }

  Future<void> checkpoint(List<TaskItem> tasks) async {
    await prefs.setString(
        _base, jsonEncode({for (final t in tasks) t.id: _hash(t)}));
  }

  // Persist the other version before replacing any task. The merge prefers local ties.
  Future<int> preserve(List<TaskItem> local, List<TaskItem> remote) async {
    final base = jsonDecode(prefs.getString(_base) ?? '{}');
    final rows = {for (final t in local) t.id: t};
    final saved = prefs.getStringList(_versions) ?? [];
    var count = 0;
    for (final r in remote) {
      final l = rows[r.id];
      if (l == null) continue;
      final a = _hash(l), b = _hash(r);
      if (a == b || a == base[r.id] || b == base[r.id]) continue;
      final losing = r.updatedAt.isAfter(l.updatedAt) ? l : r;
      final encoded = jsonEncode(losing.toJson());
      if (!saved.contains(encoded)) {
        saved.insert(0, encoded);
        count++;
      }
    }
    if (count > 0 &&
        !await prefs.setStringList(_versions, saved.take(50).toList())) {
      throw StateError(
          tr('无法保存冲突版本，已暂停同步', 'Sync paused. Failed to save conflict copy.'));
    }
    return count;
  }
}
