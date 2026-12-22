import '../models/subtask_item.dart';
import '../models/attachment_item.dart';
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

  // A single changed replica wins even when its clock runs behind.
  List<TaskItem> merge(List<TaskItem> local, List<TaskItem> remote) {
    final base = jsonDecode(prefs.getString(_base) ?? '{}');
    final rows = {for (final t in local) t.id: t};
    for (final r in remote) {
      final l = rows[r.id];
      if (l == null) {
        rows[r.id] = r;
        continue;
      }
      final a = _hash(l), b = _hash(r);
      if (a != b && a == base[r.id]) {
        rows[r.id] = r;
        continue;
      }
      if (a != b && b == base[r.id]) continue;
      if (r.updatedAt.isAfter(l.updatedAt)) rows[r.id] = r;
    }
    return rows.values.toList();
  }

  // Persist the other version before replacing any task. The merge prefers local ties.
  Map<String, dynamic> details(TaskItem task) {
    for (final raw in prefs.getStringList(_versions) ?? <String>[]) {
      final row = jsonDecode(raw) as Map<String, dynamic>;
      if (row['id'] == task.id &&
          row['updatedAt'] == task.updatedAt.millisecondsSinceEpoch &&
          _hash(TaskItem.fromJson(row)) == _hash(task)) {
        return row;
      }
    }
    return {};
  }

  Future<int> preserve(
    List<TaskItem> local,
    List<TaskItem> remote, {
    List<SubtaskItem> localSubs = const [],
    List<SubtaskItem> remoteSubs = const [],
    List<AttachmentItem> localFiles = const [],
    List<AttachmentItem> remoteFiles = const [],
  }) async {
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
      final encoded = jsonEncode({
        ...losing.toJson(),
        'subtasks': [
          for (final sub in identical(losing, l) ? localSubs : remoteSubs)
            if (sub.taskId == losing.id && !sub.isDeleted) sub.toJson()
        ],
        'attachments': [
          for (final file in identical(losing, l) ? localFiles : remoteFiles)
            if (file.taskId == losing.id && !file.isDeleted) file.toJson()
        ],
      });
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
