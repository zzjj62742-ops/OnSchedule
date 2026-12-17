import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfi, sqfliteFfiInit;

import '../models/attachment_item.dart';
import '../models/subtask_item.dart';
import '../models/task_item.dart';
import '../models/task_list.dart';

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    if (isDesktop) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final appDir = await getApplicationDocumentsDirectory();
    final dbDir = Directory(p.join(appDir.path, 'TickFlow'));
    if (!await dbDir.exists()) {
      await dbDir.create(recursive: true);
    }
    final dbPath = p.join(dbDir.path, 'tickflow.db');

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
          is_completed INTEGER NOT NULL DEFAULT 0,
          completed_at INTEGER,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          is_pinned INTEGER NOT NULL DEFAULT 0,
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
      if (oldVersion < 2) {
        try {
          await db.execute(
            'ALTER TABLE tasks ADD COLUMN is_trashed INTEGER NOT NULL DEFAULT 0',
          );
        } catch (_) {}
      }
      if (oldVersion < 3) {
        try {
          await db.execute(
            'ALTER TABLE tasks ADD COLUMN is_pinned INTEGER NOT NULL DEFAULT 0',
          );
        } catch (_) {}
      }
    }

    if (isDesktop) {
      return databaseFactory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: onCreate,
          onUpgrade: onUpgrade,
        ),
      );
    }

    return openDatabase(
      dbPath,
      version: 3,
      onCreate: onCreate,
      onUpgrade: onUpgrade,
    );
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

  Future<void> applySyncedData({
    List<TaskItem>? expectedTasks,
    required List<TaskList> lists,
    required List<TaskItem> tasks,
    required List<SubtaskItem> subtasks,
    required List<AttachmentItem> attachments,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      if (expectedTasks != null) {
        final rows = await txn.query('tasks', columns: ['id', 'updated_at']);
        final expected = {
          for (final task in expectedTasks)
            task.id: task.updatedAt.millisecondsSinceEpoch
        };
        if (rows.length != expected.length ||
            rows.any((row) => expected[row['id']] != row['updated_at'])) {
          throw StateError('本机任务已变化，将在下次同步时重试');
        }
      }
      for (final list in lists) {
        await txn.insert(
          'task_lists',
          list.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final task in tasks) {
        await txn.insert(
          'tasks',
          task.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final sub in subtasks) {
        await txn.insert(
          'subtasks',
          sub.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final att in attachments) {
        await txn.insert(
          'attachments',
          att.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> purgeExpiredTombstones(DateTime cutoffUtc) async {
    final db = await database;
    final cutoffMs = cutoffUtc.toUtc().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete(
        'task_lists',
        where: 'is_deleted = 1 AND updated_at < ?',
        whereArgs: [cutoffMs],
      );
      await txn.delete(
        'tasks',
        where: 'is_deleted = 1 AND updated_at < ?',
        whereArgs: [cutoffMs],
      );
      await txn.delete(
        'subtasks',
        where: 'is_deleted = 1 AND updated_at < ?',
        whereArgs: [cutoffMs],
      );
      await txn.delete(
        'attachments',
        where: 'is_deleted = 1 AND updated_at < ?',
        whereArgs: [cutoffMs],
      );
    });
  }
}
