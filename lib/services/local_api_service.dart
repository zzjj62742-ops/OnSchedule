import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/course_item.dart';
import '../models/subtask_item.dart';
import '../models/task_item.dart';
import '../models/task_list.dart';
import 'storage_paths.dart';

class LocalApiAdapter {
  final List<TaskList> Function() getLists;
  final List<TaskItem> Function() getTasks;
  final List<SubtaskItem> Function(String taskId) getSubtasks;
  final Future<TaskItem> Function({
    required String title,
    String? listId,
    String notes,
    TaskPriority priority,
    DateTime? dueDate,
    DateTime? reminderAt,
    RepeatRule repeatRule,
    bool isFixed,
  }) createTask;
  final Future<void> Function(TaskItem updated) updateTask;
  final Future<void> Function(TaskItem task) completeTask;
  final Future<void> Function(String taskId, String title)? addSubtask;
  final List<CourseItem> Function()? getCourses;
  final CourseTableSettings Function()? getCourseSettings;
  final Future<void> Function(List<CourseItem> items, {bool replace})?
      importCourses;
  final Future<void> Function()? syncNow;
  final Future<void> Function()? showWindow;

  const LocalApiAdapter({
    required this.getLists,
    required this.getTasks,
    required this.getSubtasks,
    required this.createTask,
    required this.updateTask,
    required this.completeTask,
    this.addSubtask,
    this.getCourses,
    this.getCourseSettings,
    this.importCourses,
    this.syncNow,
    this.showWindow,
  });
}

class LocalApiService {
  LocalApiService({this.discoveryFile, String? token}) : _fixedToken = token;

  static const discoveryFileName = 'local_api.json';
  static const activeRemindersFileName = 'active_reminders.json';
  static const _maxBodyBytes = 1024 * 1024; // 1 MB

  static String windowsAlarmTaskName(String taskId) {
    final digest = sha1.convert(utf8.encode(taskId)).toString().substring(0, 12);
    return 'OnScheduleAlarm_task_$digest';
  }

  static Future<void> cancelWindowsTaskAlarms(Iterable<String> taskIds) async {
    if (!Platform.isWindows) return;
    final names = taskIds
        .where((id) => id.isNotEmpty)
        .map(windowsAlarmTaskName)
        .toSet()
        .where((n) => RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(n))
        .toList();
    if (names.isEmpty) return;
    final listExpr = names.map((n) => "'$n'").join(',');
    final script =
        "foreach (\$n in @($listExpr)) { Unregister-ScheduledTask -TaskName \$n -Confirm:\$false -ErrorAction SilentlyContinue | Out-Null }";
    try {
      await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-Command',
          script,
        ],
      );
    } catch (e) {
      debugPrint('cancelWindowsTaskAlarms: $e');
    }
  }

  static Future<void> writeActiveReminders(
    List<TaskItem> tasks,
    DateTime? Function(TaskItem) effectiveTimeOf, {
    File? targetFile,
  }) async {
    if (targetFile == null &&
        !Platform.isWindows &&
        !Platform.isLinux &&
        !Platform.isMacOS) {
      return;
    }
    try {
      final file = targetFile ??
          File(p.join(
            (await getApplicationSupportDirectory()).path,
            activeRemindersFileName,
          ));
      await file.parent.create(recursive: true);
      final map = <String, int>{};
      for (final t in tasks) {
        if (t.isCompleted || t.isTrashed || t.isDeleted) continue;
        final when = effectiveTimeOf(t);
        if (when != null) {
          map[t.id] = when.toUtc().millisecondsSinceEpoch;
        }
      }
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({
          'updatedAt': DateTime.now().toUtc().millisecondsSinceEpoch,
          'tasks': map,
        }),
        flush: true,
      );
      await tmp.rename(file.path);
    } catch (e) {
      debugPrint('active_reminders write failed: $e');
    }
  }

  final File? discoveryFile;
  final String? _fixedToken;

  HttpServer? _server;
  File? _activeDiscoveryFile;
  String? _token;
  int? get port => _server?.port;
  String? get token => _token;
  bool get isRunning => _server != null;

  static String _generateToken() {
    final rng = Random.secure();
    return List.generate(
      16,
      (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static bool _secureEquals(String a, String b) {
    final ab = utf8.encode(a);
    final bb = utf8.encode(b);
    if (ab.length != bb.length) return false;
    var diff = 0;
    for (var i = 0; i < ab.length; i++) {
      diff |= ab[i] ^ bb[i];
    }
    return diff == 0;
  }

  static bool _isAllowedOrigin(String? origin) {
    if (origin == null || origin.trim().isEmpty) return true;
    final uri = Uri.tryParse(origin.trim());
    if (uri == null) return false;
    return const {'127.0.0.1', 'localhost', '::1'}.contains(uri.host);
  }

  static DateTime? parseTimestamp(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
    }
    if (raw is double) {
      return DateTime.fromMillisecondsSinceEpoch(raw.round(), isUtc: true);
    }
    if (raw is String) {
      final text = raw.trim();
      if (text.isEmpty) return null;
      final asInt = int.tryParse(text);
      if (asInt != null) {
        return DateTime.fromMillisecondsSinceEpoch(asInt, isUtc: true);
      }
      final parsed = DateTime.tryParse(text);
      if (parsed == null) {
        throw FormatException('Invalid timestamp: $text');
      }
      return parsed.toUtc();
    }
    throw const FormatException('Invalid timestamp type');
  }

  static bool _matchesLocalDate(TaskItem task, DateTime targetLocalDay) {
    final candidate = (task.dueDate ?? task.reminderAt)?.toLocal();
    if (candidate == null) return false;
    return candidate.year == targetLocalDay.year &&
        candidate.month == targetLocalDay.month &&
        candidate.day == targetLocalDay.day;
  }

  Future<void> start(LocalApiAdapter adapter, {int bindPort = 0}) async {
    if (_server != null) return;
    final token = _fixedToken ?? _generateToken();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, bindPort);
    _server = server;
    _token = token;

    String? dbPath;
    final file = discoveryFile ?? await _defaultDiscoveryFile();
    if (file != null) {
      try {
        await file.parent.create(recursive: true);
        dbPath = p.join(file.parent.path, databaseFileName);
        final meta = {
          'version': 1,
          'host': '127.0.0.1',
          'port': server.port,
          'token': token,
          'pid': pid,
          'dbPath': dbPath,
          'startedAt': DateTime.now().toUtc().toIso8601String(),
        };
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(jsonEncode(meta), flush: true);
        await tmp.rename(file.path);
        _activeDiscoveryFile = file;
      } catch (e) {
        debugPrint('LocalApi discovery write failed: $e');
      }
    }

    unawaited(_serve(server, adapter, token));
  }

  Future<File?> _defaultDiscoveryFile() async {
    if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) {
      return null;
    }
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, discoveryFileName));
  }

  Future<void> _serve(
    HttpServer server,
    LocalApiAdapter adapter,
    String token,
  ) async {
    await for (final req in server) {
      try {
        await _handle(req, adapter, token);
      } catch (e) {
        debugPrint('LocalApi request error: $e');
        await _sendJson(req.response, HttpStatus.internalServerError, {
          'ok': false,
          'error': 'Internal server error',
        });
      }
    }
  }

  Future<void> _handle(
    HttpRequest req,
    LocalApiAdapter adapter,
    String token,
  ) async {
    final origin = req.headers.value('origin');
    if (!_isAllowedOrigin(origin)) {
      await _sendJson(req.response, HttpStatus.forbidden, {
        'ok': false,
        'error': 'Origin not allowed',
      });
      return;
    }

    final segments = req.uri.pathSegments;
    final method = req.method.toUpperCase();

    if (method == 'GET' && segments.length == 1 && segments[0] == 'health') {
      await _sendJson(req.response, HttpStatus.ok, {
        'ok': true,
        'app': 'OnSchedule',
        'version': 1,
        'pid': pid,
      });
      return;
    }

    final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    const prefix = 'Bearer ';
    if (!auth.startsWith(prefix) ||
        !_secureEquals(auth.substring(prefix.length).trim(), token)) {
      await _sendJson(req.response, HttpStatus.unauthorized, {
        'ok': false,
        'error': 'Unauthorized',
      });
      return;
    }

    if (method == 'GET' && segments.length == 1 && segments[0] == 'lists') {
      final lists = adapter.getLists().where((l) => !l.isDeleted).toList();
      await _sendJson(req.response, HttpStatus.ok, {
        'ok': true,
        'lists': lists.map((l) => l.toJson()).toList(),
      });
      return;
    }

    if (method == 'GET' && segments.length == 1 && segments[0] == 'tasks') {
      final includeCompleted =
          req.uri.queryParameters['includeCompleted'] == 'true';
      final includeTrashed = req.uri.queryParameters['includeTrashed'] == 'true';
      final listId = req.uri.queryParameters['listId']?.trim();
      final search = req.uri.queryParameters['search']?.trim().toLowerCase();
      final dateRaw = req.uri.queryParameters['date']?.trim();
      final dateFromRaw = req.uri.queryParameters['dateFrom']?.trim();
      final dateToRaw = req.uri.queryParameters['dateTo']?.trim();
      final includeUnscheduled =
          req.uri.queryParameters['includeUnscheduled'] == 'true';

      DateTime? parseDay(String? raw) {
        if (raw == null || raw.isEmpty) return null;
        final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
        if (match == null) return null;
        return DateTime(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          int.parse(match.group(3)!),
        );
      }

      DateTime? targetDate;
      if (dateRaw != null && dateRaw.isNotEmpty) {
        targetDate = parseDay(dateRaw);
        if (targetDate == null) {
          await _sendJson(req.response, HttpStatus.badRequest, {
            'ok': false,
            'error': 'date must be YYYY-MM-DD',
          });
          return;
        }
      }
      DateTime? rangeStart;
      if (dateFromRaw != null && dateFromRaw.isNotEmpty) {
        rangeStart = parseDay(dateFromRaw);
        if (rangeStart == null) {
          await _sendJson(req.response, HttpStatus.badRequest, {
            'ok': false,
            'error': 'dateFrom must be YYYY-MM-DD',
          });
          return;
        }
      }
      DateTime? rangeEnd;
      if (dateToRaw != null && dateToRaw.isNotEmpty) {
        final d = parseDay(dateToRaw);
        if (d == null) {
          await _sendJson(req.response, HttpStatus.badRequest, {
            'ok': false,
            'error': 'dateTo must be YYYY-MM-DD',
          });
          return;
        }
        rangeEnd = DateTime(d.year, d.month, d.day, 23, 59, 59, 999);
      }

      var items = adapter.getTasks().where((t) {
        if (t.isDeleted) return false;
        if (!includeTrashed && t.isTrashed) return false;
        if (!includeCompleted && t.isCompleted) return false;
        if (listId != null && listId.isNotEmpty && t.listId != listId) {
          return false;
        }
        if (targetDate != null && !_matchesLocalDate(t, targetDate)) {
          return false;
        }
        if (rangeStart != null || rangeEnd != null) {
          final candidate = (t.dueDate ?? t.reminderAt)?.toLocal();
          if (candidate == null) {
            if (!includeUnscheduled) return false;
          } else {
            if (rangeStart != null && candidate.isBefore(rangeStart)) {
              return false;
            }
            if (rangeEnd != null && candidate.isAfter(rangeEnd)) {
              return false;
            }
          }
        }
        if (search != null &&
            search.isNotEmpty &&
            !t.title.toLowerCase().contains(search) &&
            !t.notes.toLowerCase().contains(search)) {
          return false;
        }
        return true;
      }).toList();

      items.sort((a, b) {
        final ad = a.dueDate ?? a.reminderAt;
        final bd = b.dueDate ?? b.reminderAt;
        if (ad == null && bd != null) return 1;
        if (ad != null && bd == null) return -1;
        if (ad != null && bd != null) {
          final cmp = ad.compareTo(bd);
          if (cmp != 0) return cmp;
        }
        return b.priority.value.compareTo(a.priority.value);
      });

      final payload = items
          .map((t) => {
                ...t.toJson(),
                'subtasks': adapter
                    .getSubtasks(t.id)
                    .where((s) => !s.isDeleted)
                    .map((s) => s.toJson())
                    .toList(),
              })
          .toList();

      await _sendJson(req.response, HttpStatus.ok, {
        'ok': true,
        'tasks': payload,
      });
      return;
    }

    if (method == 'POST' && segments.length == 1 && segments[0] == 'tasks') {
      final body = await _readJsonBody(req);
      if (body == null) return;
      final title = (body['title'] as String?)?.trim() ?? '';
      if (title.isEmpty) {
        await _sendJson(req.response, HttpStatus.badRequest, {
          'ok': false,
          'error': 'title is required',
        });
        return;
      }
      final listId = (body['listId'] as String?)?.trim();
      final notes = body['notes'] as String? ?? '';
      final priorityRaw = body['priority'];
      final priority = priorityRaw is int
          ? TaskPriority.fromValue(priorityRaw)
          : TaskPriority.none;
      final repeatRule = RepeatRule.fromCode(body['repeatRule'] as String?);
      final isFixed = body['isFixed'] is bool ? body['isFixed'] as bool : false;
      final DateTime? dueDate;
      final DateTime? reminderAt;
      try {
        dueDate = parseTimestamp(body['dueDate']);
        reminderAt = parseTimestamp(body['reminderAt']);
      } on FormatException catch (e) {
        await _sendJson(req.response, HttpStatus.badRequest, {
          'ok': false,
          'error': e.message,
        });
        return;
      }

      final validListId = (listId != null &&
              listId.isNotEmpty &&
              adapter.getLists().any((l) => !l.isDeleted && l.id == listId))
          ? listId
          : TaskList.inboxId;

      final task = await adapter.createTask(
        title: title,
        listId: validListId,
        notes: notes,
        priority: priority,
        dueDate: dueDate,
        reminderAt: reminderAt,
        repeatRule: repeatRule,
        isFixed: isFixed,
      );
      final rawSubtasks = body['subtasks'];
      if (rawSubtasks is List && adapter.addSubtask != null) {
        for (final item in rawSubtasks) {
          final subTitle = (item is String ? item : item?.toString() ?? '').trim();
          if (subTitle.isNotEmpty) {
            await adapter.addSubtask!(task.id, subTitle);
          }
        }
      }
      final createdSubtasks = adapter
          .getSubtasks(task.id)
          .where((s) => !s.isDeleted)
          .map((s) => s.toJson())
          .toList();
      await _sendJson(req.response, HttpStatus.created, {
        'ok': true,
        'task': {
          ...task.toJson(),
          'subtasks': createdSubtasks,
        },
      });
      return;
    }

    if (segments.length >= 2 && segments[0] == 'tasks') {
      final taskId = segments[1];
      TaskItem? existing;
      for (final t in adapter.getTasks()) {
        if (!t.isDeleted && t.id == taskId) {
          existing = t;
          break;
        }
      }
      if (existing == null) {
        await _sendJson(req.response, HttpStatus.notFound, {
          'ok': false,
          'error': 'Task not found',
        });
        return;
      }

      if (method == 'PATCH' && segments.length == 2) {
        final body = await _readJsonBody(req);
        if (body == null) return;
        final DateTime? dueDate;
        final DateTime? reminderAt;
        try {
          dueDate = body.containsKey('dueDate')
              ? parseTimestamp(body['dueDate'])
              : existing.dueDate;
          reminderAt = body.containsKey('reminderAt')
              ? parseTimestamp(body['reminderAt'])
              : existing.reminderAt;
        } on FormatException catch (e) {
          await _sendJson(req.response, HttpStatus.badRequest, {
            'ok': false,
            'error': e.message,
          });
          return;
        }

        final nextTitle = body.containsKey('title')
            ? ((body['title'] as String?)?.trim() ?? '')
            : existing.title;
        if (nextTitle.isEmpty) {
          await _sendJson(req.response, HttpStatus.badRequest, {
            'ok': false,
            'error': 'title cannot be empty',
          });
          return;
        }

        final rawListId = body.containsKey('listId')
            ? (body['listId'] as String?)?.trim()
            : existing.listId;
        final nextListId = (rawListId != null &&
                rawListId.isNotEmpty &&
                adapter.getLists().any((l) => !l.isDeleted && l.id == rawListId))
            ? rawListId
            : existing.listId;

        final updated = existing.copyWith(
          title: nextTitle,
          listId: nextListId,
          notes: body.containsKey('notes')
              ? (body['notes'] as String? ?? '')
              : existing.notes,
          priority: body['priority'] is int
              ? TaskPriority.fromValue(body['priority'] as int)
              : existing.priority,
          dueDate: dueDate,
          clearDueDate: body.containsKey('dueDate') && dueDate == null,
          reminderAt: reminderAt,
          clearReminderAt:
              body.containsKey('reminderAt') && reminderAt == null,
          repeatRule: body.containsKey('repeatRule')
              ? RepeatRule.fromCode(body['repeatRule'] as String?)
              : existing.repeatRule,
          isPinned: body['isPinned'] is bool
              ? body['isPinned'] as bool
              : existing.isPinned,
          isFixed: body['isFixed'] is bool
              ? body['isFixed'] as bool
              : existing.isFixed,
          isTrashed: body['isTrashed'] is bool
              ? body['isTrashed'] as bool
              : existing.isTrashed,
          updatedAt: DateTime.now().toUtc(),
        );
        await adapter.updateTask(updated);
        final rawSubtasks = body['subtasks'];
        if (rawSubtasks is List && adapter.addSubtask != null) {
          for (final item in rawSubtasks) {
            final subTitle = (item is String ? item : item?.toString() ?? '').trim();
            if (subTitle.isNotEmpty) {
              await adapter.addSubtask!(existing.id, subTitle);
            }
          }
        }
        TaskItem saved = updated;
        for (final t in adapter.getTasks()) {
          if (t.id == existing.id) {
            saved = t;
            break;
          }
        }
        final savedSubtasks = adapter
            .getSubtasks(existing.id)
            .where((s) => !s.isDeleted)
            .map((s) => s.toJson())
            .toList();
        await _sendJson(req.response, HttpStatus.ok, {
          'ok': true,
          'task': {
            ...saved.toJson(),
            'subtasks': savedSubtasks,
          },
        });
        return;
      }

      if (method == 'POST' && segments.length == 3 && segments[2] == 'complete') {
        if (!existing.isCompleted) {
          await adapter.completeTask(existing);
        }
        await _sendJson(req.response, HttpStatus.ok, {
          'ok': true,
          'id': existing.id,
        });
        return;
      }

      if (method == 'DELETE' && segments.length == 2) {
        final trashed = existing.copyWith(
          isTrashed: true,
          updatedAt: DateTime.now().toUtc(),
        );
        await adapter.updateTask(trashed);
        await _sendJson(req.response, HttpStatus.ok, {
          'ok': true,
          'id': existing.id,
          'isTrashed': true,
        });
        return;
      }
    }

    if (method == 'GET' && segments.length == 1 && segments[0] == 'courses') {
      final all = (adapter.getCourses?.call() ?? const <CourseItem>[])
          .where((c) => !c.isDeleted)
          .toList();
      final settings =
          adapter.getCourseSettings?.call() ?? CourseTableSettings.defaults();
      final dateStr = req.uri.queryParameters['date']?.trim();
      List<CourseItem> filtered = all;
      if (dateStr != null && dateStr.isNotEmpty) {
        final m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(dateStr);
        if (m != null) {
          final dt = DateTime(
            int.parse(m.group(1)!),
            int.parse(m.group(2)!),
            int.parse(m.group(3)!),
          );
          filtered = settings.coursesForDate(dt, all);
        }
      }
      await _sendJson(req.response, HttpStatus.ok, {
        'ok': true,
        'settings': settings.toJson(),
        'courses': filtered.map((c) => c.toJson()).toList(),
      });
      return;
    }

    if (method == 'POST' &&
        segments.length == 2 &&
        segments[0] == 'courses' &&
        segments[1] == 'import') {
      if (adapter.importCourses == null) {
        await _sendJson(req.response, HttpStatus.notImplemented, {
          'ok': false,
          'error': 'Course import not enabled',
        });
        return;
      }
      final body = await _readJsonBody(req);
      if (body == null) return;
      final rawCourses = body['courses'];
      if (rawCourses is! List) {
        await _sendJson(req.response, HttpStatus.badRequest, {
          'ok': false,
          'error': 'courses array is required',
        });
        return;
      }
      final replace = body['replace'] == true;
      final now = DateTime.now().toUtc();
      final parsed = <CourseItem>[];
      for (final raw in rawCourses) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final name = (map['name'] as String? ?? '').trim();
        if (name.isEmpty) continue;
        map['id'] = (map['id'] as String?)?.trim().isNotEmpty == true
            ? map['id']
            : 'course_${now.microsecondsSinceEpoch}_${parsed.length}';
        map['updatedAt'] = now.millisecondsSinceEpoch;
        parsed.add(CourseItem.fromJson(map));
      }
      await adapter.importCourses!(parsed, replace: replace);
      await _sendJson(req.response, HttpStatus.ok, {
        'ok': true,
        'imported': parsed.length,
        'replace': replace,
      });
      return;
    }

    if (method == 'POST' && segments.length == 1 && segments[0] == 'sync') {
      if (adapter.syncNow != null) {
        unawaited(adapter.syncNow!());
      }
      await _sendJson(req.response, HttpStatus.ok, {'ok': true});
      return;
    }

    if (method == 'POST' && segments.length == 1 && segments[0] == 'show') {
      if (adapter.showWindow != null) {
        await adapter.showWindow!();
      }
      await _sendJson(req.response, HttpStatus.ok, {'ok': true});
      return;
    }

    await _sendJson(req.response, HttpStatus.notFound, {
      'ok': false,
      'error': 'Not found',
    });
  }

  Future<Map<String, dynamic>?> _readJsonBody(HttpRequest req) async {
    final chunks = <int>[];
    await for (final chunk in req) {
      chunks.addAll(chunk);
      if (chunks.length > _maxBodyBytes) {
        await _sendJson(req.response, HttpStatus.requestEntityTooLarge, {
          'ok': false,
          'error': 'Request body too large',
        });
        return null;
      }
    }
    if (chunks.isEmpty) return {};
    try {
      final decoded = jsonDecode(utf8.decode(chunks));
      if (decoded is! Map<String, dynamic>) {
        await _sendJson(req.response, HttpStatus.badRequest, {
          'ok': false,
          'error': 'JSON object required',
        });
        return null;
      }
      return decoded;
    } catch (_) {
      await _sendJson(req.response, HttpStatus.badRequest, {
        'ok': false,
        'error': 'Invalid JSON',
      });
      return null;
    }
  }

  Future<void> _sendJson(
    HttpResponse response,
    int statusCode,
    Map<String, dynamic> body,
  ) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _token = null;
    final file = _activeDiscoveryFile;
    _activeDiscoveryFile = null;
    if (file != null) {
      try {
        if (await file.exists()) {
          final raw = await file.readAsString();
          final parsed = jsonDecode(raw);
          if (parsed is Map && parsed['pid'] == pid) {
            await file.delete();
          }
        }
      } catch (_) {}
    }
    await server?.close(force: true);
  }
}
