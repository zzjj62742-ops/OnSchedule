import 'package:flutter/foundation.dart' show mapEquals;
import 'storage_paths.dart';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

import '../models/attachment_item.dart';
import '../models/course_item.dart';
import '../models/subtask_item.dart';
import '../models/task_item.dart';
import '../models/task_list.dart';

class DatabaseService {
  DatabaseService._();
  DatabaseService.withDatabase(Database db) : _db = db;
  static final DatabaseService instance = DatabaseService._();

  Database? _db;
  String? _dbPath;

  String? get currentDbPath => _dbPath;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  // Take a consistent SQLite snapshot, including any committed WAL pages.
  static Future<void> migrateDatabase(
      DatabaseFactory factory, File source, File target) async {
    if (await target.exists() || !await source.exists()) return;
    await target.parent.create(recursive: true);
    final staging = await target.parent.createTemp('database-');
    try {
      final temp = File(p.join(staging.path, databaseFileName));
      final old = await factory.openDatabase(source.path,
          options: OpenDatabaseOptions(singleInstance: false));
      try {
        await old.execute('VACUUM INTO ?', [temp.path]);
      } finally {
        await old.close();
      }
      final copy = await factory.openDatabase(temp.path,
          options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
      try {
        if ((await copy.rawQuery('PRAGMA quick_check')).single.values.first !=
            'ok') {
          throw StateError('Database migration failed');
        }
        for (final table in [
          'tasks',
          'task_lists',
          'subtasks',
          'attachments'
        ]) {
          await copy.rawQuery('SELECT id FROM $table LIMIT 1');
        }
      } finally {
        await copy.close();
      }
      if (!await target.exists()) await temp.rename(target.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }

  Future<Database> _initDatabase() async {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    if (isDesktop) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final appDir = await getApplicationDocumentsDirectory();
    final dbDir = Directory(p.join(appDir.path, dataDirectoryName));
    if (!await dbDir.exists()) {
      await dbDir.create(recursive: true);
    }
    var dbPath = p.join(dbDir.path, databaseFileName);
    if (Platform.isWindows) {
      final target = File(p.join(
          (await getApplicationSupportDirectory()).path, databaseFileName));
      await migrateDatabase(databaseFactoryFfi, File(dbPath), target);
      dbPath = target.path;
    }
    _dbPath = dbPath;

    return openStore(isDesktop ? databaseFactoryFfi : databaseFactory, dbPath);
  }

  static Future<Database> openStore(DatabaseFactory factory, String dbPath) {
    Future<void> onCreate(Database db, int version) async {
      await db.execute('''
        CREATE TABLE task_lists (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          color_value INTEGER NOT NULL,
          sort_order INTEGER NOT NULL DEFAULT 0,
          updated_at INTEGER NOT NULL,
          is_deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');

      await db.execute('''
        CREATE TABLE tasks (
          id TEXT PRIMARY KEY,
          list_id TEXT NOT NULL,
          title TEXT NOT NULL,
          notes TEXT NOT NULL DEFAULT '',
          priority INTEGER NOT NULL DEFAULT 0,
          due_date INTEGER,
          reminder_at INTEGER,
          repeat_rule TEXT NOT NULL DEFAULT 'none',
          repeat_custom TEXT,
          is_completed INTEGER NOT NULL DEFAULT 0,
          completed_at INTEGER,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          is_pinned INTEGER NOT NULL DEFAULT 0,
          is_fixed INTEGER NOT NULL DEFAULT 0,
          is_trashed INTEGER NOT NULL DEFAULT 0,
          is_deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');

      await db.execute('''
        CREATE TABLE subtasks (
          id TEXT PRIMARY KEY,
          task_id TEXT NOT NULL,
          title TEXT NOT NULL,
          is_completed INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0,
          updated_at INTEGER NOT NULL,
          is_deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');

      await db.execute('''
        CREATE TABLE attachments (
          id TEXT PRIMARY KEY,
          task_id TEXT NOT NULL,
          file_name TEXT NOT NULL,
          remote_name TEXT NOT NULL,
          file_size INTEGER NOT NULL DEFAULT 0,
          is_image INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          is_deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');

      await db.execute('''
        CREATE TABLE courses (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          teacher TEXT NOT NULL DEFAULT '',
          location TEXT NOT NULL DEFAULT '',
          weekday INTEGER NOT NULL,
          start_section INTEGER NOT NULL,
          end_section INTEGER NOT NULL,
          weeks_json TEXT NOT NULL DEFAULT '[]',
          color_value INTEGER NOT NULL DEFAULT 4283590302,
          notes TEXT NOT NULL DEFAULT '',
          updated_at INTEGER NOT NULL,
          is_deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');

      await db.execute('CREATE INDEX idx_tasks_list_id ON tasks(list_id)');
      await db
          .execute('CREATE INDEX idx_subtasks_task_id ON subtasks(task_id)');
      await db.execute(
        'CREATE INDEX idx_attachments_task_id ON attachments(task_id)',
      );

      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db.insert('task_lists', {
        'id': TaskList.inboxId,
        'name': '收集箱',
        'color_value': 0xFF4772FA,
        'sort_order': 0,
        'updated_at': now,
        'is_deleted': 0,
      });
      await db.insert('task_lists', {
        'id': 'work',
        'name': '工作',
        'color_value': 0xFFFF8F00,
        'sort_order': 1,
        'updated_at': now,
        'is_deleted': 0,
      });
      await db.insert('task_lists', {
        'id': 'life',
        'name': '生活',
        'color_value': 0xFF26A69A,
        'sort_order': 2,
        'updated_at': now,
        'is_deleted': 0,
      });
    }

    Future<void> onUpgrade(Database db, int oldVersion, int newVersion) async {
      final columns = (await db.rawQuery('PRAGMA table_info(tasks)'))
          .map((row) => row['name'])
          .toSet();
      for (final column in ['is_trashed', 'is_pinned', 'is_fixed']) {
        if (!columns.contains(column)) {
          await db.execute(
              'ALTER TABLE tasks ADD COLUMN $column INTEGER NOT NULL DEFAULT 0');
        }
      }
      if (!columns.contains('repeat_custom')) {
        await db.execute('ALTER TABLE tasks ADD COLUMN repeat_custom TEXT');
      }
      await db.execute('''
        CREATE TABLE IF NOT EXISTS courses (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          teacher TEXT NOT NULL DEFAULT '',
          location TEXT NOT NULL DEFAULT '',
          weekday INTEGER NOT NULL,
          start_section INTEGER NOT NULL,
          end_section INTEGER NOT NULL,
          weeks_json TEXT NOT NULL DEFAULT '[]',
          color_value INTEGER NOT NULL DEFAULT 4283590302,
          notes TEXT NOT NULL DEFAULT '',
          updated_at INTEGER NOT NULL,
          is_deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');
    }

    return factory.openDatabase(dbPath,
        options: OpenDatabaseOptions(
            version: 6, onCreate: onCreate, onUpgrade: onUpgrade));
  }

  // ---------- Task Lists ----------

  Future<List<TaskList>> getAllLists({bool includeDeleted = false}) async {
    final db = await database;
    final rows = await db.query(
      'task_lists',
      where: includeDeleted ? null : 'is_deleted = 0',
      orderBy: 'sort_order ASC, updated_at ASC',
    );
    return rows.map(TaskList.fromMap).toList();
  }

  Future<void> upsertList(TaskList list) async {
    final db = await database;
    await db.insert(
      'task_lists',
      list.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------- Tasks ----------

  Future<List<TaskItem>> getAllTasks({bool includeDeleted = false}) async {
    final db = await database;
    final rows = await db.query(
      'tasks',
      where: includeDeleted ? null : 'is_deleted = 0',
      orderBy: 'is_completed ASC, priority DESC, due_date ASC, created_at DESC',
    );
    return rows.map(TaskItem.fromMap).toList();
  }

  Future<void> undoRepeat(
      TaskItem restored, String nextId, DateTime now) async {
    final db = await database;
    await db.transaction((txn) async {
      final removed = {
        'is_deleted': 1,
        'updated_at': now.millisecondsSinceEpoch
      };
      await txn.update('subtasks', removed,
          where: 'task_id = ?', whereArgs: [nextId]);
      await txn.update('tasks', removed, where: 'id = ?', whereArgs: [nextId]);
      await txn.update('tasks', restored.toMap(),
          where: 'id = ?', whereArgs: [restored.id]);
    });
  }

  Future<void> upsertTask(TaskItem task) async {
    final db = await database;
    await db.insert(
      'tasks',
      task.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------- Subtasks ----------

  Future<List<SubtaskItem>> getAllSubtasks(
      {bool includeDeleted = false}) async {
    final db = await database;
    final rows = await db.query(
      'subtasks',
      where: includeDeleted ? null : 'is_deleted = 0',
      orderBy: 'sort_order ASC, updated_at ASC',
    );
    return rows.map(SubtaskItem.fromMap).toList();
  }

  Future<void> upsertSubtask(SubtaskItem subtask) async {
    final db = await database;
    await db.insert(
      'subtasks',
      subtask.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------- Attachments ----------

  Future<List<AttachmentItem>> getAllAttachments({
    bool includeDeleted = false,
  }) async {
    final db = await database;
    final rows = await db.query(
      'attachments',
      where: includeDeleted ? null : 'is_deleted = 0',
      orderBy: 'created_at ASC',
    );
    return rows.map(AttachmentItem.fromMap).toList();
  }

  Future<void> upsertAttachment(AttachmentItem attachment) async {
    final db = await database;
    await db.insert(
      'attachments',
      attachment.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------- Batch Upsert for Sync ----------

  Future<void> verifySnapshot(SyncSnapshot expected) async {
    final db = await database;
    await db.transaction((txn) => expected.verify(txn));
  }

  Future<TaskItem?> patchText(String id, String? title, String? notes) async {
    final db = await database;
    return db.transaction((txn) async {
      final n = await txn.update(
          'tasks',
          {
            if (title != null) 'title': title,
            if (notes != null) 'notes': notes,
            'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch
          },
          where: 'id = ? AND is_deleted = 0',
          whereArgs: [id]);
      if (n == 0) return null;
      return TaskItem.fromMap(
          (await txn.query('tasks', where: 'id = ?', whereArgs: [id])).single);
    });
  }

  // Without an expected snapshot this only upserts the supplied rows.
  Future<List<TaskItem>> changeDates(
      List<TaskItem> before, List<TaskItem> after) async {
    final db = await database;
    return db.transaction((txn) async {
      final result = <TaskItem>[];
      for (var i = 0; i < before.length; i++) {
        final old = before[i], next = after[i];
        final stamp = old.updatedAt.millisecondsSinceEpoch;
        final now = DateTime.now().millisecondsSinceEpoch;
        final updated = now > stamp ? now : stamp + 1;
        final count = await txn.update(
            'tasks',
            {
              'due_date': next.dueDate?.millisecondsSinceEpoch,
              'reminder_at': next.reminderAt?.millisecondsSinceEpoch,
              'updated_at': updated,
            },
            where:
                'id = ? AND updated_at = ? AND is_deleted = 0 AND is_trashed = 0 AND is_completed = 0',
            whereArgs: [old.id, stamp]);
        if (count != 1 || old.id != next.id) throw StateError('Task changed');
        result.add(next.copyWith(
            updatedAt:
                DateTime.fromMillisecondsSinceEpoch(updated, isUtc: true)));
      }
      return result;
    });
  }

  Future<void> applySyncedData({
    SyncSnapshot? expected,
    Map<String, Set<String>> retiredRows = const {},
    required List<TaskList> lists,
    required List<TaskItem> tasks,
    required List<SubtaskItem> subtasks,
    required List<AttachmentItem> attachments,
  }) async {
    final db = await database;
    final next = SyncSnapshot(lists, tasks, subtasks, attachments);
    await db.transaction((txn) async {
      await expected?.verify(txn);
      final batch = txn.batch();
      for (final table in next.tables.keys) {
        final before = expected?.tables[table];
        final after = next.tables[table]!;
        for (final row in after.values) {
          if (!mapEquals(before?[row['id']], row)) {
            batch.insert(table, row,
                conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
        // Live rows require explicit retirement and a verified snapshot.
        if (before != null) {
          for (final id in before.keys.where((id) => !after.containsKey(id))) {
            batch.delete(table,
                where: retiredRows[table]?.contains(id) == true
                    ? 'id = ?'
                    : 'id = ? AND is_deleted = 1',
                whereArgs: [id]);
          }
        }
      }
      await batch.commit(noResult: true);
    });
  }

  // ---------- Courses ----------

  Future<List<CourseItem>> getAllCourses({bool includeDeleted = false}) async {
    final db = await database;
    final rows = await db.query(
      'courses',
      where: includeDeleted ? null : 'is_deleted = 0',
      orderBy: 'weekday ASC, start_section ASC, name ASC',
    );
    return rows.map(CourseItem.fromMap).toList();
  }

  Future<void> upsertCourse(CourseItem course) async {
    final db = await database;
    await db.insert(
      'courses',
      course.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> upsertCourses(List<CourseItem> courses) async {
    if (courses.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final c in courses) {
        batch.insert(
          'courses',
          c.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> markAllCoursesDeleted(DateTime nowUtc) async {
    final db = await database;
    await db.update(
      'courses',
      {
        'is_deleted': 1,
        'updated_at': nowUtc.toUtc().millisecondsSinceEpoch,
      },
      where: 'is_deleted = 0',
    );
  }
}

class SyncSnapshot {
  final Map<String, Map<String, Map<String, Object?>>> tables;
  static Map<String, Map<String, Object?>> _index(
          Iterable<Map<String, Object?>> rows) =>
      {for (final row in rows) row['id'] as String: row};
  SyncSnapshot(List<TaskList> lists, List<TaskItem> tasks,
      List<SubtaskItem> subtasks, List<AttachmentItem> attachments)
      : tables = {
          'task_lists': _index(lists.map((e) => e.toMap())),
          'tasks': _index(tasks.map((e) => e.toMap())),
          'subtasks': _index(subtasks.map((e) => e.toMap())),
          'attachments': _index(attachments.map((e) => e.toMap())),
        };
  Future<void> verify(Transaction txn) async {
    for (final entry in tables.entries) {
      final rows = await txn.query(entry.key);
      if (rows.length != entry.value.length ||
          rows.any((row) => !mapEquals(row, entry.value[row['id']]))) {
        throw StateError('本机数据已变化，将在下次同步时重试');
      }
    }
  }
}
