import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:onschedule/data/countdown_store.dart';
import 'package:onschedule/data/course_semester_store.dart';
import 'package:onschedule/models/attachment_item.dart';
import 'package:onschedule/models/countdown_item.dart';
import 'package:onschedule/models/course_item.dart';
import 'package:onschedule/models/subtask_item.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/services/attachment_service.dart';
import 'package:onschedule/services/database_service.dart';
import 'package:onschedule/services/desktop_service.dart';
import 'package:onschedule/services/settings_service.dart';
import 'package:onschedule/services/storage_paths.dart';
import 'package:onschedule/services/sync_service.dart';
import 'package:onschedule/services/sync_history.dart';
import 'package:onschedule/services/webdav_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;
  final now = DateTime.utc(2024, 2, 29, 17, 42, 30, 456);
  test('calendar preserves UTC, local time and subsecond precision', () {
    expect(RepeatRule.yearly.nextOccurrence(now),
        DateTime.utc(2025, 2, 28, 17, 42, 30, 456));
    expect(RepeatRule.monthly.nextOccurrence(now),
        DateTime.utc(2024, 3, 29, 17, 42, 30, 456));
    expect(RepeatRule.weekdays.nextOccurrence(DateTime(2026, 1, 30, 9)),
        DateTime(2026, 2, 2, 9));
  });
  test('only login requests start in the tray', () {
    const exe = 'D:/Program Files/如期清单/OnSchedule.exe';
    final command = DesktopService.startupCommand(exe);
    expect(command, '"$exe" --auto-start');
    expect(DesktopService.isTrayLaunch([command.split(' ').last]), isTrue);
    expect(DesktopService.isTrayLaunch([]), isFalse);
    expect(DesktopService.isTrayLaunch(['--start-in-tray-off']), isFalse);
  });
  test('login respects the saved preference and manual launches stay visible',
      () async {
    SharedPreferences.setMockInitialValues({});
    final desktop = DesktopService.instance;
    const login = ['--auto-start'];
    expect(await desktop.shouldStartHidden(login), isTrue);
    expect(await desktop.shouldStartHidden(['--start-in-tray']), isTrue);
    expect(await desktop.shouldStartHidden([]), isFalse);
    expect(await desktop.setSilentStart(false), isTrue);
    expect(await desktop.shouldStartHidden(login), isFalse);
    expect(await desktop.shouldStartHidden(['--start-in-tray']), isFalse);
    expect(await desktop.shouldStartHidden([]), isFalse);
    expect(await desktop.setSilentStart(true), isTrue);
    expect(await desktop.shouldStartHidden(login), isTrue);
  });
  test('temporary Windows installations skip startup registration', () {
    expect(DesktopService.isTemporaryInstall('C:/temp/test/app.exe', 'C:/Temp'),
        isTrue);
    expect(DesktopService.isTemporaryInstall('C:/Tempest/app.exe', 'C:/Temp'),
        isFalse);
  });
  test('attachment names are single file components', () {
    expect(checkedAttachmentName('abc_1.png'), 'abc_1.png');
    for (final name in ['', '..', 'a/b', 'a\\b', 'CON.txt', 'a.', 'a.txt ']) {
      expect(() => checkedAttachmentName(name), throwsFormatException);
    }
  });
  for (final v in [1, 2]) {
    test('upgrade from schema $v keeps existing tasks', () async {
      final dir = await Directory.systemTemp.createTemp('ons-db');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/old.db';
      final old = await factory.openDatabase(path,
          options: OpenDatabaseOptions(
              version: v,
              onCreate: (db, _) async {
                await db.execute(
                    'CREATE TABLE tasks(id TEXT PRIMARY KEY, title TEXT)');
                if (v == 2) {
                  await db.execute(
                      'ALTER TABLE tasks ADD COLUMN is_trashed INTEGER NOT NULL DEFAULT 0');
                }
                await db.insert('tasks', {'id': 't', 'title': 'keep'});
              }));
      await old.close();
      final db = await DatabaseService.openStore(factory, path);
      addTearDown(db.close);
      final row = (await db.query('tasks')).single;
      expect(row['title'], 'keep');
      expect(row['is_trashed'], 0);
      expect(row['is_pinned'], 0);
    });
  }
  group('sync', () {
    late DatabaseService db;
    late Directory dir;
    late AttachmentService files;
    const config = WebDavConfig(
        serverUrl: 'https://example.com/', username: 'test', password: 'test');
    final att = AttachmentItem(
        id: 'a',
        taskId: 't',
        remoteName: 'a.bin',
        fileName: 'file',
        fileSize: 3,
        isImage: false,
        createdAt: now,
        updatedAt: now);
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final handle =
          await DatabaseService.openStore(factory, inMemoryDatabasePath);
      addTearDown(handle.close);
      db = DatabaseService.withDatabase(handle);
      dir = await Directory.systemTemp.createTemp('ons-files');
      addTearDown(() => dir.delete(recursive: true));
      files = AttachmentService.inDirectory(dir);
    });
    SyncService service(Future<http.Response> Function(http.Request) handle) =>
        SyncService.withServices(db, files,
            createClient: () => WebDavClient(
                baseUrl: config.serverUrl,
                username: 'test',
                password: 'test',
                client: MockClient((r) async =>
                    r.method == 'MKCOL' ? http.Response('', 201) : handle(r))));
    for (final table in ['task_lists', 'tasks', 'subtasks', 'attachments']) {
      test('concurrent edit in $table cancels transaction', () async {
        await db.upsertTask(TaskItem(
            id: 't',
            title: 't',
            listId: 'inbox',
            createdAt: now,
            updatedAt: now));
        await db.upsertSubtask(
            SubtaskItem(id: 's', title: 's', taskId: 't', updatedAt: now));
        await db.upsertAttachment(att);
        final lists = await db.getAllLists();
        final tasks = await db.getAllTasks();
        final subs = await db.getAllSubtasks();
        final attachments = await db.getAllAttachments();
        final snapshot = SyncSnapshot(lists, tasks, subs, attachments);
        await (await db.database).update(table, {'is_deleted': 1});
        await expectLater(
            db.applySyncedData(
                expected: snapshot,
                lists: lists,
                tasks: tasks,
                subtasks: subs,
                attachments: attachments),
            throwsStateError);
        expect((await (await db.database).query(table)).first['is_deleted'], 1);
      });
    }
    test(
        'database relocation leaves the old copy and never overwrites a newer store',
        () async {
      final src = File('${dir.path}/original.db'),
          dest = File('${dir.path}/private/new.db');
      final original = await DatabaseService.openStore(factory, src.path);
      await DatabaseService.withDatabase(original).upsertTask(TaskItem(
          id: 'one',
          title: 'original',
          listId: 'inbox',
          createdAt: now,
          updatedAt: now));
      await original.close();
      await DatabaseService.migrateDatabase(factory, src, dest);
      final next = await DatabaseService.openStore(factory, dest.path);
      addTearDown(next.close);
      expect((await next.query('tasks')).single['title'], 'original');
      await next.update('tasks', {'title': 'new'});
      await DatabaseService.migrateDatabase(factory, src, dest);
      expect((await next.query('tasks')).single['title'], 'new');
      expect(src.existsSync(), isTrue);
    });
    test('child failure rolls back completion and spawned task', () async {
      final t = TaskItem(
          id: 'a',
          title: 'draft',
          listId: 'inbox',
          createdAt: now,
          updatedAt: now);
      await db.upsertTask(t);
      await (await db.database).execute(
          "CREATE TRIGGER bad BEFORE INSERT ON subtasks BEGIN SELECT RAISE(ABORT,'test'); END");
      await expectLater(
          db.applySyncedData(lists: [], tasks: [
            t.copyWith(isCompleted: true),
            t.copyWith(id: 'b')
          ], subtasks: [
            SubtaskItem(id: 's', taskId: 'b', title: 's', updatedAt: now)
          ], attachments: []),
          throwsA(anything));
      expect((await db.getAllTasks()).single.isCompleted, isFalse);
    });
    test('notes patch leaves concurrent title and priority intact', () async {
      await db.upsertTask(TaskItem(
          id: 'a',
          title: 'other',
          priority: TaskPriority.high,
          listId: 'inbox',
          createdAt: now,
          updatedAt: now));
      final patched = await db.patchText('a', null, 'last line');
      expect(patched!.title, 'other');
      expect(patched.notes, 'last line');
      expect(patched.priority, TaskPriority.high);
      await db.upsertTask(patched.copyWith(isDeleted: true));
      expect(await db.patchText('a', null, 'late'), isNull);
    });
    test('retired tasks require consent and stay removed', () async {
      await db.upsertTask(TaskItem(
          id: 'old',
          title: 'old',
          listId: 'inbox',
          createdAt: now,
          updatedAt: now));
      final sync = service((r) async => http.Response(
          '{"retiredIds":["t:old"]}', 200,
          headers: {'etag': '"ok"'}));
      expect((await sync.syncNow(config)).success, isFalse);
      expect(await db.getAllTasks(), hasLength(1));
      final result = await sync.syncNow(config,
          confirm: (_, action, {remember}) async => true);
      expect(result.success, isTrue, reason: result.message);
      expect(await db.getAllTasks(includeDeleted: true), isEmpty);
    });
    for (final changed in [true, false]) {
      test('weak ETag rechecks before write, changed=$changed', () async {
        var reads = 0;
        var puts = 0;
        final sync = service((r) async {
          if (r.method == 'LOCK') return http.Response('', 405);
          if (r.method == 'PUT') {
            puts++;
            expect(r.headers['If-Match'], isNull);
          }
          return http.Response(
              ++reads > 1 && changed
                  ? '{"tasks":[],"new":true}'
                  : '{"tasks":[]}',
              200,
              headers: {'etag': 'W/"a"'});
        });
        final result = await sync.syncNow(config,
            confirm: (_, action, {remember}) async => true);
        expect(result.success, !changed, reason: result.message);
        expect(puts, changed ? 0 : 1);
      });
    }
    test('batch reschedule rolls back stale rows and supports undo', () async {
      final rows = [
        for (final id in ['one', 'two'])
          TaskItem(
              id: id,
              title: id,
              listId: 'inbox',
              createdAt: now,
              updatedAt: now,
              dueDate: now)
      ];
      for (final t in rows) {
        await db.upsertTask(t);
      }
      final next = [
        for (final t in rows)
          t.copyWith(dueDate: now.add(const Duration(days: 1)))
      ];
      final saved = await db.changeDates(rows, next);
      final restored = await db.changeDates(saved, rows);
      await expectLater(
          db.changeDates([restored.first, rows.last], next), throwsStateError);
      expect((await db.getAllTasks()).every((t) => t.dueDate == now), isTrue);
    });
    test('compatibility consent is scoped, rechecks remote and can be revoked',
        () async {
      final prefs = await SharedPreferences.getInstance();
      var puts = 0, reads = 0;
      final sync = service((r) async {
        if (r.method == 'LOCK') return http.Response('', 405);
        if (r.method == 'PUT') puts++;
        return http.Response(
            ++reads == 2 ? '{"tasks":[],"changed":true}' : '{"tasks":[]}', 200);
      });
      await sync.syncNow(config, confirm: (_, action, {remember}) async {
        remember!();
        return true;
      });
      expect(puts, 0);
      await prefs.reload();
      final h = SyncHistory(prefs, config);
      expect(h.allowCompatibility, isTrue);
      expect(
          SyncHistory(prefs, const WebDavConfig(username: 'other'))
              .allowCompatibility,
          isFalse);
      expect((await sync.syncNow(config)).success, isTrue);
      expect(puts, 1);
      await h.setCompatibility(false);
      expect(SyncHistory(prefs, config).allowCompatibility, isFalse);
    });
    for (final mode in ['ok', 'changed', 'busy', 'invalid', 'failed']) {
      test('exclusive WebDAV lock: $mode', () async {
        var locks = 0, unlocks = 0, puts = 0, reads = 0;
        final sync = service((r) async {
          switch (r.method) {
            case 'LOCK':
              locks++;
              if (mode == 'busy' && locks == 1) return http.Response('', 423);
              if (mode == 'invalid') return http.Response('', 200);
              return http.Response('', 200,
                  headers: {'lock-token': '<opaquelocktoken:abc>'});
            case 'UNLOCK':
              expect(r.headers['Lock-Token'], '<opaquelocktoken:abc>');
              unlocks++;
              return http.Response('', 204);
            case 'PUT':
              puts++;
              expect(r.headers['If'], '(<opaquelocktoken:abc>)');
              return http.Response('', mode == 'failed' ? 500 : 204);
            case 'GET':
              reads++;
              return http.Response(
                  mode == 'changed' && reads > 1
                      ? '{"tasks":[],"changed":true}'
                      : '{"tasks":[]}',
                  200);
            default:
              return http.Response('', 201);
          }
        });
        final result = await sync.syncNow(config);
        expect(result.success, mode != 'failed' && mode != 'invalid',
            reason: result.message);
        expect(locks, mode == 'busy' || mode == 'changed' ? 2 : 1);
        expect(puts, mode == 'invalid' ? 0 : 1);
        expect(unlocks, mode == 'changed' ? 2 : puts);
      });
    }
    test('missing ETag does not allow blind overwrite', () async {
      var puts = 0;
      final sync = service((r) async {
        if (r.method == 'LOCK') return http.Response('', 405);
        if (r.method == 'PUT') puts++;
        return http.Response('{"tasks":[]}', 200);
      });
      expect((await sync.syncNow(config)).success, isFalse);
      expect(puts, 0);
    });
    test('fresh attachment deletion never removes remote binary', () async {
      await db.upsertAttachment(
          att.copyWith(isDeleted: true, updatedAt: DateTime.now().toUtc()));
      var deletes = 0;
      final sync = service((r) async {
        if (r.method == 'DELETE') deletes++;
        return http.Response('', r.method == 'GET' ? 404 : 201);
      });
      expect((await sync.syncNow(config)).success, isTrue);
      expect(deletes, 0);
    });
    test('same size corrupt attachment cannot replace a local file', () async {
      final file = await files.getLocalFile('a.bin');
      await file.writeAsBytes([9]);
      final client = WebDavClient(
          baseUrl: config.serverUrl,
          username: 'test',
          password: 'test',
          client: MockClient((r) async => http.Response.bytes([1, 2, 3], 200)));
      expect(
          await client.downloadFile('a.bin', file, 3, digest: '0' * 64), false);
      expect(await file.readAsBytes(), [9]);
    });
    test('412 retries with fresh state then 304 skips uploads', () async {
      int puts = 0;
      final sync = service((r) async {
        if (r.method == 'GET') {
          if (r.headers['if-none-match'] == '"ok"') {
            return http.Response('', 304);
          }
          return http.Response('', 404);
        }
        expect(r.method, 'PUT');
        return ++puts == 1
            ? http.Response('', 412)
            : http.Response('', 201, headers: {'etag': '"ok"'});
      });
      expect((await sync.syncNow(config)).success, isTrue);
      expect((await sync.syncNow(config)).success, isTrue);
      expect(puts, 2);
    });
    test('partial attachment is discarded and retried', () async {
      await db.upsertAttachment(att);
      final file = await files.getLocalFile(att.remoteName);
      int gets = 0;
      final sync = service((r) async {
        if (r.url.path.endsWith('a.bin')) {
          return http.Response.bytes(++gets == 1 ? [1] : [1, 2, 3], 200);
        }
        return http.Response('', r.method == 'GET' ? 404 : 201);
      });
      expect((await sync.syncNow(config)).success, isFalse);
      expect(await dir.list().toList(), isEmpty);
      expect((await sync.syncNow(config)).success, isTrue);
      expect(await file.readAsBytes(), [1, 2, 3]);
    });
    test('failed snapshot upload preserves deleted binary until confirmed',
        () async {
      await db.upsertAttachment(att.copyWith(isDeleted: true));
      final file = await files.getLocalFile(att.remoteName);
      await file.writeAsBytes([1, 2, 3]);
      bool fail = true;
      final sync = service((r) async {
        if (r.method == 'GET') return http.Response('', 404);
        if (r.method == 'DELETE') return http.Response('', 204);
        return http.Response('', fail ? 503 : 201);
      });
      expect((await sync.syncNow(config)).success, isFalse);
      expect(await file.exists(), isTrue);
      fail = false;
      expect((await sync.syncNow(config)).success, isTrue);
      expect(await file.exists(), isFalse);
      expect((await sync.syncNow(config)).success, isTrue);
      expect(await db.getAllAttachments(includeDeleted: true), isEmpty);
    });
    test('file upload and edit during PUT', () async {
      await db.upsertAttachment(att);
      await (await files.getLocalFile(att.remoteName)).writeAsBytes([1, 2, 3]);
      final sync = service((r) async {
        if (r.method != 'PUT') return http.Response('', 404);
        if (r.url.path.endsWith('a.bin')) {
          expect(r.bodyBytes, [1, 2, 3]);
        } else {
          expect(jsonDecode(r.body)['attachments'], hasLength(1));
          await db.upsertList(
              (await db.getAllLists()).first.copyWith(name: 'changed'));
        }
        return http.Response('', 201);
      });
      expect((await sync.syncNow(config)).success, isFalse);
      expect((await db.getAllLists()).first.name, 'changed');
    });

    test('syncCourses uses If-Match on strong ETag and retries 412', () async {
      await db.upsertCourse(
        CourseItem(
          id: 'c1',
          name: '地球化学',
          weekday: 1,
          startSection: 1,
          endSection: 2,
          weeks: const [1, 2],
          updatedAt: now,
        ),
      );
      var puts = 0;
      var gets = 0;
      final sync = service((r) async {
        if (r.method == 'GET' && r.url.path.endsWith('courses.json')) {
          gets++;
          final remoteBody = jsonEncode({
            'version': 2,
            'settings': CourseTableSettings.defaults(now).toJson(),
            'courses': [
              CourseItem(
                id: 'c2',
                name: '矿物学',
                weekday: 2,
                startSection: 3,
                endSection: 4,
                weeks: const [1, 2],
                updatedAt: now,
              ).toJson(),
            ],
            'semesterArchives': const [],
          });
          return http.Response.bytes(
            utf8.encode(remoteBody),
            200,
            headers: {
              'etag': gets == 1 ? '"v1"' : '"v2"',
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        if (r.method == 'PUT' && r.url.path.endsWith('courses.json')) {
          puts++;
          expect(r.headers['If-Match'], puts == 1 ? '"v1"' : '"v2"');
          return puts == 1
              ? http.Response('', 412)
              : http.Response('', 204, headers: {'etag': '"v3"'});
        }
        return http.Response('', 201);
      });

      final res = await sync.syncCourses(
        config,
        CourseTableSettings.defaults(now),
      );
      expect(res.success, isTrue, reason: res.message);
      expect(puts, 2);
      expect(gets, 2);
      final all = await db.getAllCourses();
      expect(all.map((c) => c.id).toSet(), {'c1', 'c2'});
    });

    test('syncNow merges countdowns bidirectionally via sync_data.json',
        () async {
      final newer = now.add(const Duration(minutes: 5));
      await CountdownStore.replaceAll([
        CountdownItem(
          id: 'cd_local',
          title: '本地新版纪念日',
          targetDate: DateTime(2027, 2, 6),
          emoji: '❤️',
          tags: const ['纪念日'],
          updatedAt: newer,
        ),
      ]);

      Map<String, dynamic>? uploadedPayload;
      final sync = service((r) async {
        if (r.method == 'GET' && r.url.path.endsWith('sync_data.json')) {
          final remoteBody = jsonEncode({
            'version': 1,
            'syncedAt': now.millisecondsSinceEpoch,
            'retiredIds': const [],
            'attachmentSha256': const {},
            'lists': const [],
            'tasks': const [],
            'subtasks': const [],
            'attachments': const [],
            'countdowns': [
              CountdownItem(
                id: 'cd_local',
                title: '远端旧版纪念日',
                targetDate: DateTime(2027, 2, 6),
                updatedAt: now,
              ).toJson(),
              CountdownItem(
                id: 'cd_remote',
                title: '远端新增生日',
                targetDate: DateTime(2027, 5, 1),
                emoji: '🎂',
                tags: const ['生日'],
                updatedAt: newer,
              ).toJson(),
            ],
          });
          return http.Response.bytes(
            utf8.encode(remoteBody),
            200,
            headers: {
              'etag': '"cd-v1"',
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        if (r.method == 'PUT' && r.url.path.endsWith('sync_data.json')) {
          uploadedPayload =
              jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
          return http.Response('', 204, headers: {'etag': '"cd-v2"'});
        }
        return http.Response('', 201);
      });

      final res = await sync.syncNow(config);
      expect(res.success, isTrue, reason: res.message);
      expect(res.dataChanged, isTrue);

      final uploadedCountdowns = (uploadedPayload?['countdowns'] as List)
          .map((e) => CountdownItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final uploadedById = {for (final c in uploadedCountdowns) c.id: c};
      expect(uploadedById['cd_local']?.title, '本地新版纪念日');
      expect(uploadedById['cd_remote']?.title, '远端新增生日');

      final localAfter = await CountdownStore.loadAll();
      final localById = {for (final c in localAfter) c.id: c};
      expect(localById['cd_local']?.title, '本地新版纪念日');
      expect(localById['cd_remote']?.title, '远端新增生日');
    });

    test(
        'syncNow merges courses, courseSettings, and semesterArchives bidirectionally via sync_data.json',
        () async {
      final newer = now.add(const Duration(minutes: 10));
      final localSettings = CourseTableSettings.defaults(now);
      await db.upsertCourse(
        CourseItem(
          id: 'c_local',
          name: '本地课程',
          weekday: 1,
          startSection: 1,
          endSection: 2,
          weeks: const [1, 2, 3],
          updatedAt: now,
        ),
      );
      await CourseSemesterStore.replaceAll([
        CourseSemesterArchive(
          id: 'sem_local',
          name: '2026 春季',
          settings: localSettings.copyWith(
            semesterName: '2026 春季',
            updatedAt: now,
          ),
          courses: const [],
          archivedAt: now,
        ),
      ]);

      final remoteSettings = CourseTableSettings(
        semesterStart: DateTime(2026, 9, 7),
        totalWeeks: 18,
        semesterName: '2026 秋季',
        updatedAt: newer,
      );
      final remoteCourse = CourseItem(
        id: 'c_remote',
        name: '云端课程',
        weekday: 3,
        startSection: 5,
        endSection: 6,
        weeks: const [1, 2, 3, 4],
        updatedAt: newer,
      );
      final remoteArchive = CourseSemesterArchive(
        id: 'sem_remote',
        name: '2025 秋季',
        settings: remoteSettings,
        courses: [remoteCourse],
        archivedAt: newer,
      );

      Map<String, dynamic>? uploadedPayload;
      final sync = service((r) async {
        if (r.method == 'GET' && r.url.path.endsWith('sync_data.json')) {
          final remoteBody = jsonEncode({
            'version': 1,
            'syncedAt': newer.millisecondsSinceEpoch,
            'retiredIds': const [],
            'attachmentSha256': const {},
            'lists': const [],
            'tasks': const [],
            'subtasks': const [],
            'attachments': const [],
            'countdowns': const [],
            'courses': [remoteCourse.toJson()],
            'courseSettings': remoteSettings.toJson(),
            'semesterArchives': [remoteArchive.toJson()],
          });
          return http.Response.bytes(
            utf8.encode(remoteBody),
            200,
            headers: {
              'etag': '"course-v1"',
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        if (r.method == 'PUT' && r.url.path.endsWith('sync_data.json')) {
          uploadedPayload =
              jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
          return http.Response('', 204, headers: {'etag': '"course-v2"'});
        }
        return http.Response('', 201);
      });

      final res = await sync.syncNow(config);
      expect(res.success, isTrue, reason: res.message);
      expect(res.dataChanged, isTrue);

      final uploadedCourses = (uploadedPayload?['courses'] as List)
          .map((e) => CourseItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      expect(uploadedCourses.map((c) => c.id).toSet(), {'c_local', 'c_remote'});
      final uploadedSettings = CourseTableSettings.fromJson(
        Map<String, dynamic>.from(uploadedPayload?['courseSettings'] as Map),
      );
      expect(uploadedSettings.semesterName, '2026 秋季');
      expect(uploadedSettings.totalWeeks, 18);
      final uploadedArchives = (uploadedPayload?['semesterArchives'] as List)
          .map((e) => CourseSemesterArchive.fromJson(
              Map<String, dynamic>.from(e as Map)))
          .toList();
      expect(
        uploadedArchives.map((a) => a.id).toSet(),
        {'sem_local', 'sem_remote'},
      );

      final localCoursesAfter = await db.getAllCourses();
      expect(localCoursesAfter.map((c) => c.id).toSet(), {'c_local', 'c_remote'});
      final prefs = await SharedPreferences.getInstance();
      final savedSettings = CourseTableSettings.loadFromRaw(
        prefs.getString(CourseTableSettings.prefsKey),
      );
      expect(savedSettings.semesterName, '2026 秋季');
      expect(savedSettings.semesterStart, DateTime(2026, 9, 7));
      final archivesAfter = await CourseSemesterStore.loadAll();
      expect(
        archivesAfter.map((a) => a.id).toSet(),
        {'sem_local', 'sem_remote'},
      );
    });

    test('syncCourses defaults blank remoteFolder to OnSchedule', () async {
      final seenPaths = <String>[];
      const blankFolderConfig = WebDavConfig(
        serverUrl: 'https://example.com/',
        remoteFolder: '   ',
        username: 'test',
        password: 'test',
      );
      final sync = service((r) async {
        seenPaths.add(r.url.path);
        if (r.method == 'GET') return http.Response('', 404);
        return http.Response('', 201, headers: {'etag': '"c-1"'});
      });

      final res = await sync.syncCourses(
        blankFolderConfig,
        CourseTableSettings.defaults(now),
      );
      expect(res.success, isTrue, reason: res.message);
      expect(seenPaths, isNotEmpty);
      expect(
        seenPaths.any((p) => p.endsWith('/OnSchedule/courses.json')),
        isTrue,
      );
      expect(
        seenPaths.any((p) => p == '/courses.json'),
        isFalse,
      );
    });

    test('pullLegacyCoursesIfPresent imports courses.json without PUT',
        () async {
      final newer = now.add(const Duration(minutes: 5));
      final legacyCourse = CourseItem(
        id: 'legacy_c1',
        name: '旧版课表课程',
        weekday: 4,
        startSection: 1,
        endSection: 2,
        weeks: const [1, 2, 3],
        updatedAt: newer,
      );
      final legacySettings = CourseTableSettings(
        semesterStart: DateTime(2026, 9, 7),
        totalWeeks: 18,
        semesterName: '2026 秋季',
        updatedAt: newer,
      );
      final legacyArchive = CourseSemesterArchive(
        id: 'legacy_sem1',
        name: '2025 秋季',
        settings: legacySettings,
        courses: [legacyCourse],
        archivedAt: newer,
      );

      final sync = service((r) async {
        expect(r.method, 'GET', reason: 'Must be strictly read-only');
        expect(r.url.path.endsWith('/OnSchedule/courses.json'), isTrue);
        final body = jsonEncode({
          'version': 2,
          'settings': legacySettings.toJson(),
          'courses': [legacyCourse.toJson()],
          'semesterArchives': [legacyArchive.toJson()],
        });
        return http.Response.bytes(
          utf8.encode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final res = await sync.pullLegacyCoursesIfPresent(
        config,
        CourseTableSettings.defaults(now),
      );
      expect(res.imported, isTrue);
      expect(res.settings?.semesterName, '2026 秋季');
      final coursesAfter = await db.getAllCourses();
      expect(coursesAfter.map((c) => c.id).toSet(), {'legacy_c1'});
      final archivesAfter = await CourseSemesterStore.loadAll();
      expect(archivesAfter.map((a) => a.id).toSet(), {'legacy_sem1'});
    });

    test('pullLegacyCoursesIfPresent returns false on 404 without PUT',
        () async {
      var puts = 0;
      final sync = service((r) async {
        if (r.method == 'PUT') puts++;
        return http.Response('', 404);
      });

      final res = await sync.pullLegacyCoursesIfPresent(
        config,
        CourseTableSettings.defaults(now),
      );
      expect(res.imported, isFalse);
      expect(puts, 0);
    });
  });
}
