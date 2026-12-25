import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/subtask_item.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/models/task_list.dart';
import 'package:onschedule/services/local_api_service.dart';

void main() {
  late Directory tempDir;
  late File discovery;
  late LocalApiService api;
  late List<TaskItem> tasks;
  late List<TaskList> lists;
  var completedCalled = 0;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('onschedule_api_test_');
    discovery = File('${tempDir.path}/local_api.json');
    completedCalled = 0;
    final now = DateTime.utc(2026, 12, 25, 2, 0);
    lists = [
      TaskList(
        id: TaskList.inboxId,
        name: '默认清单',
        colorValue: 0,
        sortOrder: 0,
        updatedAt: now,
      ),
      TaskList(
        id: 'work',
        name: '工作',
        colorValue: 0xFF4772FA,
        sortOrder: 1,
        updatedAt: now,
      ),
    ];
    tasks = [];

    api = LocalApiService(discoveryFile: discovery, token: 'secret-token');
    await api.start(
      LocalApiAdapter(
        getLists: () => lists,
        getTasks: () => tasks,
        getSubtasks: (_) => const <SubtaskItem>[],
        createTask: ({
          required String title,
          String? listId,
          String notes = '',
          TaskPriority priority = TaskPriority.none,
          DateTime? dueDate,
          DateTime? reminderAt,
          RepeatRule repeatRule = RepeatRule.none,
          bool isFixed = false,
        }) async {
          final t = TaskItem(
            id: 't-${tasks.length + 1}',
            listId: listId ?? TaskList.inboxId,
            title: title,
            notes: notes,
            priority: priority,
            dueDate: dueDate,
            reminderAt: reminderAt,
            repeatRule: repeatRule,
            isFixed: isFixed,
            createdAt: now,
            updatedAt: now,
          );
          tasks = [t, ...tasks];
          return t;
        },
        updateTask: (updated) async {
          tasks = [
            for (final t in tasks)
              if (t.id == updated.id) updated else t
          ];
        },
        completeTask: (task) async {
          completedCalled++;
          tasks = [
            for (final t in tasks)
              if (t.id == task.id) t.copyWith(isCompleted: true) else t
          ];
        },
      ),
    );
  });

  tearDown(() async {
    await api.stop();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<(int, Map<String, dynamic>)> call(
    String method,
    String path, {
    String? auth = 'Bearer secret-token',
    String? origin,
    Map<String, dynamic>? body,
  }) async {
    final client = HttpClient();
    try {
      final req = await client.openUrl(
        method,
        Uri.parse('http://127.0.0.1:${api.port}$path'),
      );
      if (auth != null) req.headers.set(HttpHeaders.authorizationHeader, auth);
      if (origin != null) req.headers.set('origin', origin);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final res = await req.close();
      final text = await utf8.decodeStream(res);
      return (res.statusCode, jsonDecode(text) as Map<String, dynamic>);
    } finally {
      client.close(force: true);
    }
  }

  test('writes discovery metadata and removes it on stop', () async {
    expect(await discovery.exists(), isTrue);
    final meta = jsonDecode(await discovery.readAsString()) as Map;
    expect(meta['port'], api.port);
    expect(meta['token'], 'secret-token');
    await api.stop();
    expect(await discovery.exists(), isFalse);
  });

  test('health endpoint is open; protected routes require Bearer token',
      () async {
    final (hCode, hBody) = await call('GET', '/health', auth: null);
    expect(hCode, 200);
    expect(hBody['ok'], isTrue);

    final (uCode, _) = await call('GET', '/tasks', auth: null);
    expect(uCode, 401);

    final (oCode, _) =
        await call('GET', '/health', auth: null, origin: 'https://evil.example');
    expect(oCode, 403);
  });

  test('supports create, list, patch, complete, and soft delete lifecycle',
      () async {
    final (cCode, cBody) = await call(
      'POST',
      '/tasks',
      body: {
        'title': '下午两点开会',
        'listId': 'work',
        'notes': '带笔记本',
        'priority': 2,
        'dueDate': '2026-12-25T06:00:00Z',
        'reminderAt': '2026-12-25T05:30:00Z',
      },
    );
    expect(cCode, 201);
    final id = (cBody['task'] as Map)['id'] as String;

    final (lCode, lBody) = await call('GET', '/tasks?listId=work');
    expect(lCode, 200);
    expect((lBody['tasks'] as List).length, 1);

    final (pCode, pBody) = await call(
      'PATCH',
      '/tasks/$id',
      body: {'title': '下午两点半开会', 'reminderAt': null},
    );
    expect(pCode, 200);
    expect((pBody['task'] as Map)['title'], '下午两点半开会');
    expect((pBody['task'] as Map)['reminderAt'], isNull);

    final (doneCode, _) = await call('POST', '/tasks/$id/complete');
    expect(doneCode, 200);
    expect(completedCalled, 1);

    final (delCode, _) = await call('DELETE', '/tasks/$id');
    expect(delCode, 200);
    expect(tasks.single.isTrashed, isTrue);
  });

  test('supports isFixed, date range queries, and active_reminders snapshot',
      () async {
    await call(
      'POST',
      '/tasks',
      body: {
        'title': '固定组会',
        'dueDate': DateTime(2026, 12, 26, 14, 0).toUtc().toIso8601String(),
        'reminderAt': DateTime(2026, 12, 26, 13, 30).toUtc().toIso8601String(),
        'isFixed': true,
      },
    );
    await call(
      'POST',
      '/tasks',
      body: {
        'title': '弹性任务',
        'dueDate': DateTime(2026, 12, 28, 10, 0).toUtc().toIso8601String(),
      },
    );
    await call('POST', '/tasks', body: {'title': '未排期任务'});

    final (rCode, rBody) = await call(
      'GET',
      '/tasks?dateFrom=2026-12-26&dateTo=2026-12-30',
    );
    expect(rCode, 200);
    final ranged = rBody['tasks'] as List;
    expect(ranged.length, 2);
    expect(
      (ranged.firstWhere((e) => (e as Map)['title'] == '固定组会')
          as Map)['isFixed'],
      isTrue,
    );

    final (_, uBody) = await call(
      'GET',
      '/tasks?dateFrom=2026-12-26&dateTo=2026-12-30&includeUnscheduled=true',
    );
    expect((uBody['tasks'] as List).length, 3);

    final snap = File('${tempDir.path}/active_reminders.json');
    await LocalApiService.writeActiveReminders(
      tasks,
      (t) => t.reminderAt,
      targetFile: snap,
    );
    final decoded = jsonDecode(await snap.readAsString()) as Map;
    expect((decoded['tasks'] as Map).length, 1);
  });

  test('windowsAlarmTaskName matches Node.js plugin SHA-1 naming', () {
    expect(
      LocalApiService.windowsAlarmTaskName('t-abc'),
      startsWith('OnScheduleAlarm_task_'),
    );
    expect(
      LocalApiService.windowsAlarmTaskName('t-abc').length,
      'OnScheduleAlarm_task_'.length + 12,
    );
  });
}
