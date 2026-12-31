import 'package:onschedule/language.dart';
import 'storage_paths.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'dart:math';
import 'sync_history.dart';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/attachment_item.dart';
import '../data/countdown_store.dart';
import '../data/course_semester_store.dart';
import '../data/focus_stats_store.dart';
import '../data/habit_store.dart';
import '../data/holiday_prefs_store.dart';
import '../data/note_store.dart';
import '../data/review_store.dart';
import '../data/synced_prefs_store.dart';
import '../models/countdown_item.dart';
import '../models/course_item.dart';
import '../models/focus_session.dart';
import '../models/habit_item.dart';
import '../models/holiday_engine.dart';
import '../models/note_item.dart';
import '../models/review_models.dart';
import '../models/subtask_item.dart';
import '../models/synced_prefs.dart';
import '../models/task_item.dart';
import '../models/task_list.dart';
import 'attachment_service.dart';
import 'database_service.dart';
import 'settings_service.dart';
import 'webdav_client.dart';

typedef SyncConfirmation = Future<bool> Function(String warning, String action,
    {void Function()? remember});

class SyncResult {
  final int? statusCode;
  final int? retryAfterSeconds;
  final bool success;
  final String message;
  final int uploadedAttachments;
  final int downloadedAttachments;
  final int conflictCount;
  final bool dataChanged;
  final DateTime syncedAt;

  const SyncResult({
    this.statusCode,
    this.retryAfterSeconds,
    required this.success,
    required this.message,
    this.uploadedAttachments = 0,
    this.downloadedAttachments = 0,
    this.conflictCount = 0,
    this.dataChanged = false,
    required this.syncedAt,
  });
}

class SyncService {
  SyncService._()
      : this.withServices(DatabaseService.instance, AttachmentService.instance);
  SyncService.withServices(this.db, this.attachmentSvc, {this.createClient});
  final DatabaseService db;
  final AttachmentService attachmentSvc;
  final WebDavClient Function()? createClient;
  static final SyncService instance = SyncService._();

  static const _kSyncedAttachmentsKey = 'webdav_synced_attachments_v1';
  static const _kCleanedDeletedAttachmentsKey =
      'webdav_cleaned_deleted_attachments_v1';
  static const _kLastRemoteEtagKey = 'webdav_last_remote_etag_v1';
  static const _kLastSyncedLocalDigestKey =
      'webdav_last_synced_local_digest_v1';
  static const int maxCompletedArchiveIds = 2000;
  static const String completedArchiveOverflowKey =
      'completedArchiveOverflowCount';
  final Set<String> _ensuredFolders = {};

  static Future<List<String>> persistBoundedCompletedArchive(
    SharedPreferences prefs,
    Iterable<String> ids,
  ) async {
    final deduped = <String>[];
    final seen = <String>{};
    for (final id in ids) {
      if (id.isNotEmpty && seen.add(id)) deduped.add(id);
    }
    var kept = deduped;
    if (deduped.length > maxCompletedArchiveIds) {
      final overflow = deduped.length - maxCompletedArchiveIds;
      final prevOverflow = prefs.getInt(completedArchiveOverflowKey) ?? 0;
      await prefs.setInt(completedArchiveOverflowKey, prevOverflow + overflow);
      kept = deduped.sublist(overflow);
    }
    await prefs.setStringList('completedArchive', kept);
    return kept;
  }

  static Duration computeRetryDelay(
    int attempt, {
    int? retryAfterSeconds,
    int? statusCode,
    int jitterMs = 0,
  }) {
    if (retryAfterSeconds != null) {
      return Duration(seconds: retryAfterSeconds.clamp(1, 30));
    }
    if (statusCode == 412 && attempt == 1) {
      return Duration(milliseconds: 200 + jitterMs);
    }
    final shift = (attempt - 1).clamp(0, 4);
    final baseMs = (1000 * (1 << shift)).clamp(1000, 10000);
    return Duration(milliseconds: baseMs + jitterMs);
  }

  static bool _isRetryableStatus(int? code) =>
      code == 412 || code == 423 || code == 429 || code == 503;

  static List<T> mergeByUpdatedAt<T>({
    required List<T> local,
    required List<T> remote,
    required String Function(T) getId,
    required DateTime Function(T) getUpdatedAt,
  }) {
    final map = <String, T>{};
    for (final item in local) {
      map[getId(item)] = item;
    }
    for (final item in remote) {
      final id = getId(item);
      final existing = map[id];
      if (existing == null ||
          getUpdatedAt(item).isAfter(getUpdatedAt(existing))) {
        map[id] = item;
      }
    }
    return map.values.toList();
  }

  String _canonicalDigest({
    required List<TaskList> lists,
    required List<TaskItem> tasks,
    required List<SubtaskItem> subtasks,
    required List<AttachmentItem> attachments,
    List<CountdownItem> countdowns = const [],
    HolidayPreferences? holidayPrefs,
    List<HabitItem> habits = const [],
    List<FocusSessionRecord> focusSessions = const [],
    List<MoodCheckIn> moodCheckIns = const [],
    SyncedPrefs? userPrefs,
    List<NoteItem> notes = const [],
    List<NoteCategory> noteCategories = const [],
    List<CourseItem> courses = const [],
    CourseTableSettings? courseSettings,
    List<CourseSemesterArchive> semesterArchives = const [],
  }) {
    final sortedLists = [...lists]..sort((a, b) => a.id.compareTo(b.id));
    final sortedTasks = [...tasks]..sort((a, b) => a.id.compareTo(b.id));
    final sortedSubtasks = [...subtasks]..sort((a, b) => a.id.compareTo(b.id));
    final sortedAttachments = [...attachments]
      ..sort((a, b) => a.id.compareTo(b.id));
    final sortedCountdowns = [...countdowns]
      ..sort((a, b) => a.id.compareTo(b.id));
    final sortedHabits = [...habits]..sort((a, b) => a.id.compareTo(b.id));
    final sortedFocus = [...focusSessions]
      ..sort((a, b) => a.id.compareTo(b.id));
    final sortedMoods = [...moodCheckIns]
      ..sort((a, b) => a.date.compareTo(b.date));
    final sortedNotes = [...notes]..sort((a, b) => a.id.compareTo(b.id));
    final sortedNoteCats = [...noteCategories]
      ..sort((a, b) => a.id.compareTo(b.id));
    final sortedCourses = [...courses]..sort((a, b) => a.id.compareTo(b.id));
    final sortedSemesterArchives = [...semesterArchives]
      ..sort((a, b) => a.id.compareTo(b.id));

    final rawJson = jsonEncode({
      'lists': sortedLists.map((e) => e.toJson()).toList(),
      'tasks': sortedTasks.map((e) => e.toJson()).toList(),
      'subtasks': sortedSubtasks.map((e) => e.toJson()).toList(),
      'attachments': sortedAttachments.map((e) => e.toJson()).toList(),
      'countdowns': sortedCountdowns.map((e) => e.toJson()).toList(),
      if (holidayPrefs != null && !holidayPrefs.isDefaultUntouched)
        'holidayPrefs': holidayPrefs.toJson(),
      if (sortedHabits.isNotEmpty)
        'habits': sortedHabits.map((e) => e.toJson()).toList(),
      if (sortedFocus.isNotEmpty)
        'focusSessions': sortedFocus.map((e) => e.toJson()).toList(),
      if (sortedMoods.isNotEmpty)
        'moodCheckIns': sortedMoods.map((e) => e.toJson()).toList(),
      if (userPrefs != null && !userPrefs.isDefaultUntouched)
        'userPrefs': userPrefs.toJson(),
      if (sortedNotes.isNotEmpty)
        'notes': sortedNotes.map((e) => e.toJson()).toList(),
      if (sortedNoteCats.isNotEmpty)
        'noteCategories': sortedNoteCats.map((e) => e.toJson()).toList(),
      if (sortedCourses.isNotEmpty)
        'courses': sortedCourses.map((e) => e.toJson()).toList(),
      if (courseSettings != null && !courseSettings.isDefaultUntouched)
        'courseSettings': courseSettings.toJson(),
      if (sortedSemesterArchives.isNotEmpty)
        'semesterArchives':
            sortedSemesterArchives.map((e) => e.toJson()).toList(),
    });
    return sha256.convert(utf8.encode(rawJson)).toString();
  }

  Future<SyncResult> syncNow(WebDavConfig config,
      {SyncConfirmation? confirm}) async {
    if (!config.isConfigured) {
      return SyncResult(
        success: false,
        message: tr('请先在同步设置中填写 WebDAV 地址、账号和应用密码',
            'Enter your WebDAV URL, account and app password in settings.'),
        syncedAt: DateTime.now(),
      );
    }
    // Retry up to 2 times with exponential backoff on optimistic-lock / busy errors.
    final rng = Random();
    var res = await _syncOnce(config, confirm);
    for (var attempt = 1; attempt <= 2; attempt++) {
      if (res.success || !_isRetryableStatus(res.statusCode)) break;
      final delay = computeRetryDelay(
        attempt,
        retryAfterSeconds: res.retryAfterSeconds,
        statusCode: res.statusCode,
        jitterMs: rng.nextInt(300),
      );
      await Future<void>.delayed(delay);
      res = await _syncOnce(config, confirm);
    }
    return res;
  }

  Future<SyncResult> _syncOnce(
      WebDavConfig config, SyncConfirmation? confirm) async {
    final client = createClient?.call() ??
        WebDavClient(
          baseUrl: config.serverUrl,
          username: config.username,
          password: config.password,
        );

    try {
      final folder = WebDavConfig.folderOrDefault(
          config.remoteFolder.trim().replaceAll(RegExp(r'^/+|/+$'), ''));
      final attachmentsFolder = '$folder/attachments';
      final dataFile = '$folder/sync_data.json';
      final folderCacheKey = '${config.serverUrl}|${config.username}|$folder';
      final scope = sha256
          .convert(utf8.encode(folderCacheKey))
          .toString()
          .substring(0, 16);
      final syncedAttachmentsKey = '${_kSyncedAttachmentsKey}_$scope';
      final cleanedDeletedAttachmentsKey =
          '${_kCleanedDeletedAttachmentsKey}_$scope';
      final lastRemoteEtagKey = '${_kLastRemoteEtagKey}_$scope';
      final lastSyncedLocalDigestKey = '${_kLastSyncedLocalDigestKey}_$scope';

      // Ensure remote directories only once per app session
      if (!_ensuredFolders.contains(folderCacheKey)) {
        await client.ensureDirectory(folder);
        await client.ensureDirectory(attachmentsFolder);
        _ensuredFolders.add(folderCacheKey);
      }

      // 1. Load local state (including soft-deleted rows)

      final prefs = await SharedPreferences.getInstance();
      final localLists = await db.getAllLists(includeDeleted: true);
      final localTasks = await db.getAllTasks(includeDeleted: true);
      final localSubtasks = await db.getAllSubtasks(includeDeleted: true);
      final localAttachments = await db.getAllAttachments(includeDeleted: true);
      final localCountdowns = await CountdownStore.loadAll();
      final localHolidayPrefs = await HolidayPrefsStore.load();
      final localHabits = await HabitStore.loadAll();
      final localFocus = await FocusStatsStore.loadAll();
      final localMoods = await ReviewStore.loadAll();
      final localUserPrefs = await SyncedPrefsStore.load();
      final localNotes = await NoteStore.loadAllNotes();
      final localNoteCats = await NoteStore.loadAllCategories();
      final localCourses = await db.getAllCourses(includeDeleted: true);
      final localCourseSettings = CourseTableSettings.loadFromRaw(
        prefs.getString(CourseTableSettings.prefsKey),
      );
      final localSemesterArchives = await CourseSemesterStore.loadAll();

      final localDigest = _canonicalDigest(
        lists: localLists,
        tasks: localTasks,
        subtasks: localSubtasks,
        attachments: localAttachments,
        countdowns: localCountdowns,
        holidayPrefs: localHolidayPrefs,
        habits: localHabits,
        focusSessions: localFocus,
        moodCheckIns: localMoods,
        userPrefs: localUserPrefs,
        notes: localNotes,
        noteCategories: localNoteCats,
        courses: localCourses,
        courseSettings: localCourseSettings,
        semesterArchives: localSemesterArchives,
      );

      final history = SyncHistory(prefs, config);
      final auditKey = 'attachmentAudit_$scope';
      final audit = DateTime.now().millisecondsSinceEpoch -
              (prefs.getInt(auditKey) ?? 0) >=
          const Duration(days: 1).inMilliseconds;
      final knownRemoteAttachments =
          (prefs.getStringList(syncedAttachmentsKey) ?? []).toSet();
      if (audit) knownRemoteAttachments.clear();
      final cleanedDeletedAttachments =
          (prefs.getStringList(cleanedDeletedAttachmentsKey) ?? []).toSet();
      final lastRemoteEtag = prefs.getString(lastRemoteEtagKey);
      final lastSyncedLocalDigest = prefs.getString(lastSyncedLocalDigestKey);

      final expected =
          SyncSnapshot(localLists, localTasks, localSubtasks, localAttachments);
      final tombstoneCutoff =
          DateTime.now().toUtc().subtract(const Duration(days: 30));
      final purgeDue = localLists.any(
              (e) => e.isDeleted && e.updatedAt.isBefore(tombstoneCutoff)) ||
          localTasks.any(
              (e) => e.isDeleted && e.updatedAt.isBefore(tombstoneCutoff)) ||
          localSubtasks.any(
              (e) => e.isDeleted && e.updatedAt.isBefore(tombstoneCutoff)) ||
          localAttachments
              .any((e) => e.isDeleted && e.updatedAt.isBefore(tombstoneCutoff)) ||
          localCountdowns
              .any((e) => e.isDeleted && e.updatedAt.isBefore(tombstoneCutoff));
      var hasPendingAttachmentWork = false;
      for (final att in localAttachments) {
        if (att.isDeleted) {
          if (att.updatedAt.isBefore(tombstoneCutoff) &&
              !cleanedDeletedAttachments.contains(att.remoteName)) {
            hasPendingAttachmentWork = true;
            break;
          }
        } else {
          final localFile = await attachmentSvc.getLocalFile(att.remoteName);
          if (!await localFile.exists() ||
              await localFile.length() != att.fileSize ||
              !knownRemoteAttachments.contains(att.remoteName)) {
            hasPendingAttachmentWork = true;
            break;
          }
        }
      }

      // 2. Conditional GET with If-None-Match (HTTP 304 = 0 bytes downloaded!)
      final canUse304FastPath = !purgeDue &&
          !hasPendingAttachmentWork &&
          lastRemoteEtag != null &&
          lastRemoteEtag.isNotEmpty &&
          lastSyncedLocalDigest == localDigest;

      final downloadRes = await client.downloadBytesConditional(
        dataFile,
        ifNoneMatch: canUse304FastPath ? lastRemoteEtag : null,
      );

      if (downloadRes.notModified && canUse304FastPath) {
        if (!history.hasCheckpoint) await history.checkpoint(localTasks);
        final now = DateTime.now();
        await SettingsService.instance.updateLastSyncAt(now);
        return SyncResult(
          success: true,
          message: tr('同步成功（已是最新）', 'Up to date'),
          dataChanged: false,
          syncedAt: now,
        );
      }

      var remoteLists = <TaskList>[];
      var remoteTasks = <TaskItem>[];
      var remoteSubtasks = <SubtaskItem>[];
      var remoteAttachments = <AttachmentItem>[];
      var remoteCountdowns = <CountdownItem>[];
      HolidayPreferences? remoteHolidayPrefs;
      var remoteHabits = <HabitItem>[];
      var remoteFocus = <FocusSessionRecord>[];
      var remoteMoods = <MoodCheckIn>[];
      SyncedPrefs? remoteUserPrefs;
      var remoteNotes = <NoteItem>[];
      var remoteNoteCats = <NoteCategory>[];
      var remoteCourses = <CourseItem>[];
      CourseTableSettings? remoteCourseSettings;
      var remoteSemesterArchives = <CourseSemesterArchive>[];
      final retired = <String>{};
      final hashes = <String, String>{};
      var hashesChanged = false;
      var hasRemoteSnapshot = false;

      final remoteBytes = downloadRes.bytes;
      if (remoteBytes != null && remoteBytes.isNotEmpty) {
        hasRemoteSnapshot = true;
        final decoded =
            jsonDecode(utf8.decode(remoteBytes)) as Map<String, dynamic>;
        retired.addAll((decoded['retiredIds'] as List? ?? []).cast<String>());
        hashes.addAll(
            Map<String, String>.from(decoded['attachmentSha256'] ?? {}));
        remoteLists = (decoded['lists'] as List<dynamic>? ?? [])
            .map((e) => TaskList.fromJson(e as Map<String, dynamic>))
            .toList();
        remoteTasks = (decoded['tasks'] as List<dynamic>? ?? [])
            .map((e) => TaskItem.fromJson(e as Map<String, dynamic>))
            .toList();
        remoteSubtasks = (decoded['subtasks'] as List<dynamic>? ?? [])
            .map((e) => SubtaskItem.fromJson(e as Map<String, dynamic>))
            .toList();
        remoteAttachments = (decoded['attachments'] as List<dynamic>? ?? [])
            .map((e) => AttachmentItem.fromJson(e as Map<String, dynamic>))
            .toList();
        remoteCountdowns = (decoded['countdowns'] as List<dynamic>? ?? [])
            .whereType<Map>()
            .map((e) => CountdownItem.fromJson(Map<String, dynamic>.from(e)))
            .where((c) => c.id.isNotEmpty)
            .toList();
        if (decoded['holidayPrefs'] is Map) {
          remoteHolidayPrefs = HolidayPreferences.fromJson(
            Map<String, dynamic>.from(decoded['holidayPrefs'] as Map),
          );
        }
        remoteHabits = (decoded['habits'] as List? ?? [])
            .whereType<Map>()
            .map((e) => HabitItem.fromJson(Map<String, dynamic>.from(e)))
            .where((h) => h.id.isNotEmpty)
            .toList();
        remoteFocus = (decoded['focusSessions'] as List? ?? [])
            .whereType<Map>()
            .map((e) => FocusSessionRecord.fromJson(Map<String, dynamic>.from(e)))
            .where((s) => s.id.isNotEmpty)
            .toList();
        remoteMoods = (decoded['moodCheckIns'] as List? ?? [])
            .whereType<Map>()
            .map((e) => MoodCheckIn.fromJson(Map<String, dynamic>.from(e)))
            .where((m) => m.date.isNotEmpty)
            .toList();
        if (decoded['userPrefs'] is Map) {
          remoteUserPrefs = SyncedPrefs.fromJson(
            Map<String, dynamic>.from(decoded['userPrefs'] as Map),
          );
        }
        remoteNotes = (decoded['notes'] as List? ?? [])
            .whereType<Map>()
            .map((e) => NoteItem.fromJson(Map<String, dynamic>.from(e)))
            .where((n) => n.id.isNotEmpty)
            .toList();
        remoteNoteCats = (decoded['noteCategories'] as List? ?? [])
            .whereType<Map>()
            .map((e) => NoteCategory.fromJson(Map<String, dynamic>.from(e)))
            .where((c) => c.id.isNotEmpty)
            .toList();
        remoteCourses = (decoded['courses'] as List? ?? [])
            .whereType<Map>()
            .map((e) => CourseItem.fromJson(Map<String, dynamic>.from(e)))
            .where((c) => c.id.isNotEmpty)
            .toList();
        if (decoded['courseSettings'] is Map) {
          remoteCourseSettings = CourseTableSettings.fromJson(
            Map<String, dynamic>.from(decoded['courseSettings'] as Map),
          );
        }
        remoteSemesterArchives = (decoded['semesterArchives'] as List? ?? [])
            .whereType<Map>()
            .map((e) =>
                CourseSemesterArchive.fromJson(Map<String, dynamic>.from(e)))
            .where((a) => a.id.isNotEmpty)
            .toList();
      }

      final remoteDigest = hasRemoteSnapshot
          ? _canonicalDigest(
              lists: remoteLists,
              tasks: remoteTasks,
              subtasks: remoteSubtasks,
              attachments: remoteAttachments,
              countdowns: remoteCountdowns,
              holidayPrefs: remoteHolidayPrefs,
              habits: remoteHabits,
              focusSessions: remoteFocus,
              moodCheckIns: remoteMoods,
              userPrefs: remoteUserPrefs,
              notes: remoteNotes,
              noteCategories: remoteNoteCats,
              courses: remoteCourses,
              courseSettings: remoteCourseSettings,
              semesterArchives: remoteSemesterArchives,
            )
          : '';

      // 3. Merge via Last-Write-Wins
      final mergedLists = mergeByUpdatedAt<TaskList>(
        local: localLists,
        remote: remoteLists,
        getId: (e) => e.id,
        getUpdatedAt: (e) => e.updatedAt,
      );
      final conflicts = await history.preserve(localTasks, remoteTasks,
          localSubs: localSubtasks,
          remoteSubs: remoteSubtasks,
          localFiles: localAttachments,
          remoteFiles: remoteAttachments);
      final mergedTasks = history.merge(localTasks, remoteTasks);
      final mergedSubtasks = mergeByUpdatedAt<SubtaskItem>(
        local: localSubtasks,
        remote: remoteSubtasks,
        getId: (e) => e.id,
        getUpdatedAt: (e) => e.updatedAt,
      );
      final mergedAttachments = mergeByUpdatedAt<AttachmentItem>(
        local: localAttachments,
        remote: remoteAttachments,
        getId: (e) => e.id,
        getUpdatedAt: (e) => e.updatedAt,
      );
      final mergedCountdowns =
          CountdownStore.merge(localCountdowns, remoteCountdowns);
      final mergedHolidayPrefs = remoteHolidayPrefs == null
          ? localHolidayPrefs
          : HolidayPreferences.merge(localHolidayPrefs, remoteHolidayPrefs);
      final mergedHabits = HabitItem.merge(localHabits, remoteHabits);
      final mergedFocus = FocusSessionRecord.merge(localFocus, remoteFocus);
      final mergedMoods = MoodCheckIn.merge(localMoods, remoteMoods);
      final mergedUserPrefs = remoteUserPrefs == null
          ? localUserPrefs
          : (remoteUserPrefs.updatedAt.isAfter(localUserPrefs.updatedAt)
              ? remoteUserPrefs
              : localUserPrefs);
      final mergedNotes = NoteItem.merge(localNotes, remoteNotes);
      final mergedNoteCats =
          NoteCategory.merge(localNoteCats, remoteNoteCats);
      final mergedCourses = mergeByUpdatedAt<CourseItem>(
        local: localCourses,
        remote: remoteCourses,
        getId: (e) => e.id,
        getUpdatedAt: (e) => e.updatedAt,
      );
      final mergedCourseSettings = (remoteCourseSettings != null &&
              remoteCourseSettings.updatedAt
                  .isAfter(localCourseSettings.updatedAt))
          ? remoteCourseSettings
          : localCourseSettings;
      final mergedSemesterArchives = CourseSemesterStore.mergeArchives(
        localSemesterArchives,
        remoteSemesterArchives,
      );

      final removed = <String, Set<String>>{};
      void exclude<T>(String table, List<T> rows, String Function(T) id,
          bool Function(T) retiredRow) {
        final ids = rows.where(retiredRow).map(id).toSet();
        if (ids.isEmpty) return;
        removed[table] = ids;
        rows.removeWhere((row) => ids.contains(id(row)));
      }

      bool gone(String id) => retired.contains('t:$id');
      exclude('tasks', mergedTasks, (t) => t.id, (t) => gone(t.id));
      exclude('task_lists', mergedLists, (l) => l.id,
          (l) => retired.contains('l:${l.id}'));
      exclude('subtasks', mergedSubtasks, (s) => s.id,
          (s) => gone(s.taskId) || retired.contains('s:${s.id}'));
      exclude('attachments', mergedAttachments, (a) => a.id,
          (a) => gone(a.taskId) || retired.contains('a:${a.id}'));
      final count = removed.entries.fold<int>(
          0,
          (n, entry) =>
              n +
              entry.value
                  .where((id) =>
                      expected.tables[entry.key]?[id]?['is_deleted'] == 0)
                  .length);
      if (count > 0) {
        final warning = tr(
            '云端已永久删除相关记录。接受删除会移除本机 $count 条记录（含关联项）。如需保留，请取消并先导出备份。',
            'Remote deletions affect $count local records including related items. Cancel and export a backup to keep a copy.');
        if (confirm == null ||
            !await confirm(warning, tr('接受删除', 'Accept deletions'))) {
          throw StateError(warning);
        }
      }
      final seen = <String>{};
      for (final att in mergedAttachments) {
        if (att.fileSize < 0 ||
            !seen.add(checkedAttachmentName(att.remoteName).toLowerCase())) {
          throw FormatException(
              tr('无效或重复的附件', 'Invalid or duplicate attachment'));
        }
      }
      String pathFor(AttachmentItem att) =>
          '$attachmentsFolder/${Uri.encodeComponent(att.remoteName)}';
      // 4. Sync attachment binaries (skip already-synced attachments via cache!)
      var knownChanged = audit;
      var cleanedChanged = false;

      var uploaded = 0;
      var downloaded = 0;
      var missing = 0;

      Future<void> transfer(AttachmentItem att) async {
        if (att.isDeleted) return;
        final remotePath = pathFor(att);
        final localFile = await attachmentSvc.getLocalFile(att.remoteName);
        final expectedHash = hashes[att.remoteName];
        var valid = await localFile.exists() &&
            await localFile.length() == att.fileSize;
        if (valid &&
            (audit ||
                expectedHash == null ||
                !knownRemoteAttachments.contains(att.remoteName))) {
          final actual =
              (await sha256.bind(localFile.openRead()).first).toString();
          if (expectedHash == null) {
            hashes[att.remoteName] = actual;
            hashesChanged = true;
          } else {
            valid = actual == expectedHash;
          }
        }
        if (valid) {
          if (!knownRemoteAttachments.contains(att.remoteName)) {
            if (!await client.exists(remotePath)) {
              await client.uploadFile(remotePath, localFile);
              uploaded++;
            }
          }
        } else {
          if (!await client.downloadFile(remotePath, localFile, att.fileSize,
              digest: expectedHash)) {
            missing++;
            return;
          }
          if (expectedHash == null) {
            hashes[att.remoteName] =
                (await sha256.bind(localFile.openRead()).first).toString();
            hashesChanged = true;
          }
          downloaded++;
        }
        if (knownRemoteAttachments.add(att.remoteName)) knownChanged = true;
      }

      for (var i = 0; i < mergedAttachments.length; i += 2) {
        await Future.wait(mergedAttachments.skip(i).take(2).map(transfer));
      }

      // 4.5 Physically purge permanently-deleted tombstones older than 30 days

      final prunedLists = mergedLists
          .where((e) => !(e.isDeleted && e.updatedAt.isBefore(tombstoneCutoff)))
          .toList();
      final prunedTasks = mergedTasks
          .where((e) => !(e.isDeleted && e.updatedAt.isBefore(tombstoneCutoff)))
          .toList();
      final prunedSubtasks = mergedSubtasks
          .where((e) => !(e.isDeleted && e.updatedAt.isBefore(tombstoneCutoff)))
          .toList();
      final prunedAttachments = <AttachmentItem>[];
      for (final att in mergedAttachments) {
        final expired = att.isDeleted &&
            att.updatedAt.isBefore(tombstoneCutoff) &&
            cleanedDeletedAttachments.contains(att.remoteName);
        if (expired) {
          if (cleanedDeletedAttachments.remove(att.remoteName)) {
            cleanedChanged = true;
          }
        } else {
          prunedAttachments.add(att);
        }
      }

      for (final t in mergedTasks) {
        if (t.isDeleted && t.updatedAt.isBefore(tombstoneCutoff)) {
          if (t.isCompleted) retired.add('c:${t.id}');
          retired.add('t:${t.id}');
        }
      }
      for (final t in mergedLists) {
        if (t.isDeleted && t.updatedAt.isBefore(tombstoneCutoff)) {
          retired.add('l:${t.id}');
        }
      }
      for (final t in mergedSubtasks) {
        if (t.isDeleted && t.updatedAt.isBefore(tombstoneCutoff)) {
          retired.add('s:${t.id}');
        }
      }
      for (final t in mergedAttachments) {
        if (t.isDeleted && !prunedAttachments.contains(t)) {
          retired.add('a:${t.id}');
        }
      }
      final prunedCountdowns = mergedCountdowns
          .where((e) => !(e.isDeleted && e.updatedAt.isBefore(tombstoneCutoff)))
          .toList();
      final finalDigest = _canonicalDigest(
        lists: prunedLists,
        tasks: prunedTasks,
        subtasks: prunedSubtasks,
        attachments: prunedAttachments,
        countdowns: prunedCountdowns,
        holidayPrefs: mergedHolidayPrefs,
        habits: mergedHabits,
        focusSessions: mergedFocus,
        moodCheckIns: mergedMoods,
        userPrefs: mergedUserPrefs,
        notes: mergedNotes,
        noteCategories: mergedNoteCats,
        courses: mergedCourses,
        courseSettings: mergedCourseSettings,
        semesterArchives: mergedSemesterArchives,
      );

      final localChanged = finalDigest != localDigest;
      await db.verifySnapshot(expected);

      // 6. Upload merged JSON snapshot ONLY if remote is missing or differs
      final needUploadJson =
          hashesChanged || !hasRemoteSnapshot || finalDigest != remoteDigest;
      String? finalEtag = downloadRes.etag;
      if (needUploadJson) {
        final tag = downloadRes.etag?.trim();
        final fallback = hasRemoteSnapshot &&
            (tag == null || !RegExp(r'^"[^"\x00-\x20\x7f]*"$').hasMatch(tag));
        final lock = fallback ? await client.lockExisting(dataFile) : null;
        try {
          if (fallback) {
            final warning = tr(
                '网盘未提供可靠的版本标识。兼容写入会先复查云端内容，但多台设备同时同步仍可能覆盖修改。请错开同步时间。记住选择后，本机对此账号和目录的自动同步也会使用兼容写入。',
                'Strong ETag unavailable. A recheck cannot prevent concurrent overwrites. Avoid simultaneous sync. Remembering applies to background sync for this account and folder on this device.');
            if (lock == null && !history.allowCompatibility) {
              var saveChoice = false;
              if (confirm == null ||
                  !await confirm(warning, tr('仅本次兼容写入', 'Allow once'),
                      remember: () {
                    saveChoice = true;
                  })) {
                throw WebDavException(warning);
              }
              if (saveChoice) await history.setCompatibility(true);
            }
            final fresh = await client.downloadBytesConditional(dataFile);
            if (fresh.bytes == null ||
                sha256.convert(fresh.bytes!) != sha256.convert(remoteBytes!)) {
              throw WebDavException(
                  tr('云端已变化，已取消写入，请重新同步', 'Remote changed. Sync again.'),
                  statusCode: lock == null ? null : 412);
            }
            await db.verifySnapshot(expected);
          }
          final payload = {
            'retiredIds': retired.toList()..sort(),
            'attachmentSha256': {
              for (final a in prunedAttachments)
                if (hashes.containsKey(a.remoteName))
                  a.remoteName: hashes[a.remoteName]
            },
            'version': 1,
            'syncedAt': DateTime.now().toUtc().millisecondsSinceEpoch,
            'lists': prunedLists.map((e) => e.toJson()).toList(),
            'tasks': prunedTasks.map((e) => e.toJson()).toList(),
            'subtasks': prunedSubtasks.map((e) => e.toJson()).toList(),
            'attachments': prunedAttachments.map((e) => e.toJson()).toList(),
            'countdowns': prunedCountdowns.map((e) => e.toJson()).toList(),
            if (!mergedHolidayPrefs.isDefaultUntouched)
              'holidayPrefs': mergedHolidayPrefs.toJson(),
            if (mergedHabits.isNotEmpty)
              'habits': mergedHabits.map((e) => e.toJson()).toList(),
            if (mergedFocus.isNotEmpty)
              'focusSessions': mergedFocus.map((e) => e.toJson()).toList(),
            if (mergedMoods.isNotEmpty)
              'moodCheckIns': mergedMoods.map((e) => e.toJson()).toList(),
            if (!mergedUserPrefs.isDefaultUntouched)
              'userPrefs': mergedUserPrefs.toJson(),
            if (mergedNotes.isNotEmpty)
              'notes': mergedNotes.map((e) => e.toJson()).toList(),
            if (mergedNoteCats.isNotEmpty)
              'noteCategories': mergedNoteCats.map((e) => e.toJson()).toList(),
            if (mergedCourses.isNotEmpty)
              'courses': mergedCourses.map((e) => e.toJson()).toList(),
            if (!mergedCourseSettings.isDefaultUntouched)
              'courseSettings': mergedCourseSettings.toJson(),
            if (mergedSemesterArchives.isNotEmpty)
              'semesterArchives':
                  mergedSemesterArchives.map((e) => e.toJson()).toList(),
          };
          final jsonBytes =
              Uint8List.fromList(utf8.encode(jsonEncode(payload)));
          finalEtag = await client.uploadBytes(
            dataFile,
            jsonBytes,
            contentType: 'application/json; charset=utf-8',
            createOnly: !hasRemoteSnapshot,
            ifMatch: hasRemoteSnapshot && !fallback ? tag : null,
            lockToken: lock,
          );
        } finally {
          if (lock != null) await client.releaseLock(dataFile, lock);
        }
      }

      // Recheck all four tables inside the write transaction after network I/O.
      if (localChanged) {
        await db.applySyncedData(
            expected: expected,
            retiredRows: removed,
            lists: prunedLists,
            tasks: prunedTasks,
            subtasks: prunedSubtasks,
            attachments: prunedAttachments);
        await CountdownStore.replaceAll(prunedCountdowns);
        if (!mergedHolidayPrefs.isDefaultUntouched) {
          await HolidayPrefsStore.save(mergedHolidayPrefs);
        }
        if (mergedHabits.isNotEmpty || remoteHabits.isNotEmpty) {
          await HabitStore.replaceAll(mergedHabits);
        }
        if (mergedFocus.isNotEmpty || remoteFocus.isNotEmpty) {
          await FocusStatsStore.replaceAll(mergedFocus);
        }
        if (mergedMoods.isNotEmpty || remoteMoods.isNotEmpty) {
          await ReviewStore.replaceAll(mergedMoods);
        }
        if (!mergedUserPrefs.isDefaultUntouched) {
          await SyncedPrefsStore.save(mergedUserPrefs);
        }
        if (mergedNotes.isNotEmpty || remoteNotes.isNotEmpty) {
          await NoteStore.replaceAllNotes(mergedNotes);
        }
        if (mergedNoteCats.isNotEmpty || remoteNoteCats.isNotEmpty) {
          await NoteStore.replaceAllCategories(mergedNoteCats);
        }
        if (mergedCourses.isNotEmpty) {
          await db.upsertCourses(mergedCourses);
        }
        if (!mergedCourseSettings.isDefaultUntouched) {
          await prefs.setString(
            CourseTableSettings.prefsKey,
            jsonEncode(mergedCourseSettings.toJson()),
          );
        }
        if (mergedSemesterArchives.isNotEmpty ||
            remoteSemesterArchives.isNotEmpty) {
          await CourseSemesterStore.replaceAll(mergedSemesterArchives);
        }
        // Sync image files referenced by active notes
        final noteImages = <String>{
          for (final n in mergedNotes)
            if (!n.isDeleted && !n.isTrashed) ...n.imageNames,
        };
        for (final name in noteImages) {
          try {
            final localFile = await attachmentSvc.getLocalFile(name);
            final remotePath = '$attachmentsFolder/$name';
            if (await localFile.exists()) {
              if (!knownRemoteAttachments.contains(name)) {
                await client.uploadBytes(
                  remotePath,
                  await localFile.readAsBytes(),
                  contentType: 'image/png',
                );
                knownRemoteAttachments.add(name);
                uploaded++;
              }
            } else {
              final imgBytes = await client.downloadBytes(remotePath);
              if (imgBytes != null && imgBytes.isNotEmpty) {
                await localFile.writeAsBytes(imgBytes, flush: true);
                knownRemoteAttachments.add(name);
                downloaded++;
              }
            }
          } catch (_) {}
        }
      } else {
        await db.verifySnapshot(expected);
      }
      final previous = prefs.getStringList('completedArchive') ?? <String>[];
      final archive = {
        ...previous,
        for (final key in retired)
          if (key.startsWith('c:')) key.substring(2)
      };
      final keptArchive = await persistBoundedCompletedArchive(prefs, archive);
      await history.checkpoint(prunedTasks);
      if (missing > 0) {
        return SyncResult(
            success: false,
            message: tr('任务已同步，$missing 个附件缺失或大小不符，将重试',
                'Tasks synced. Retrying $missing missing or incomplete files.'),
            dataChanged: true,
            syncedAt: DateTime.now());
      }
      // Never remove binaries until both replicas accepted the metadata.
      for (final att in prunedAttachments
          .where((a) => a.isDeleted && a.updatedAt.isBefore(tombstoneCutoff))) {
        if (knownRemoteAttachments.remove(att.remoteName)) knownChanged = true;
        if (cleanedDeletedAttachments.contains(att.remoteName)) continue;
        try {
          await client.delete(pathFor(att));
          await attachmentSvc.deleteLocalFile(att.remoteName);
          cleanedDeletedAttachments.add(att.remoteName);
          cleanedChanged = true;
        } on Exception {
          // Retain the tombstone and retry at the next sync.
        }
      }
      if (audit) {
        await prefs.setInt(auditKey, DateTime.now().millisecondsSinceEpoch);
      }
      if (knownChanged) {
        await prefs.setStringList(
            syncedAttachmentsKey, knownRemoteAttachments.toList());
      }
      if (cleanedChanged) {
        await prefs.setStringList(
            cleanedDeletedAttachmentsKey, cleanedDeletedAttachments.toList());
      }
      // Persist ETag & synced local digest so idle polls return HTTP 304 (0 bytes)
      await prefs.setString(lastSyncedLocalDigestKey, finalDigest);
      if (finalEtag != null && finalEtag.isNotEmpty) {
        await prefs.setString(lastRemoteEtagKey, finalEtag);
      } else {
        await prefs.remove(lastRemoteEtagKey);
      }

      final now = DateTime.now();
      await SettingsService.instance.updateLastSyncAt(now);

      final extra = (uploaded > 0 || downloaded > 0)
          ? tr('（上传附件 $uploaded 个，下载附件 $downloaded 个）',
              ' ($uploaded uploaded, $downloaded downloaded)')
          : (needUploadJson || localChanged
              ? ''
              : tr('（已是最新）', ' (up to date)'));
      return SyncResult(
        success: true,
        message: conflicts > 0
            ? tr('同步完成，发现 $conflicts 条并发修改，旧版本已保留在「同步冲突」中',
                'Synced with $conflicts concurrent edits; older copies saved in Sync conflicts')
            : tr('同步成功$extra', 'Synced$extra'),
        uploadedAttachments: uploaded,
        downloadedAttachments: downloaded,
        conflictCount: conflicts,
        dataChanged: localChanged ||
            keptArchive.length != previous.length ||
            uploaded > 0 ||
            downloaded > 0,
        syncedAt: now,
      );
    } catch (e) {
      // Clear folder cache on error so next attempt re-verifies remote paths
      _ensuredFolders.clear();
      return SyncResult(
        success: false,
        statusCode: e is WebDavException ? e.statusCode : null,
        retryAfterSeconds: e is WebDavException ? e.retryAfterSeconds : null,
        message: e is SocketException || e is TimeoutException
            ? tr('等待联网 · 连接失败或超时',
                'Waiting for network · Connection failed or timed out')
            : e is WebDavException || e is StateError
                ? tr('同步失败：$e', 'Sync failed: $e')
                : tr('同步失败：${e.runtimeType}，请检查服务器与本地数据',
                    'Sync failed: ${e.runtimeType}. Check server and local data.'),
        syncedAt: DateTime.now(),
      );
    } finally {
      client.close();
    }
  }

  /// Read-only pull from legacy `courses.json` so users upgrading from v5.6.2
  /// or earlier automatically migrate courses into `sync_data.json` without
  /// clicking the manual sync button. Never performs PUT or MKCOL.
  Future<({bool imported, CourseTableSettings? settings})>
      pullLegacyCoursesIfPresent(
    WebDavConfig config,
    CourseTableSettings localSettings,
  ) async {
    if (!config.isConfigured) {
      return (imported: false, settings: null);
    }
    final client = createClient != null
        ? createClient!()
        : WebDavClient(
            baseUrl: config.serverUrl,
            username: config.username,
            password: config.password,
          );
    try {
      final folder = WebDavConfig.folderOrDefault(
          config.remoteFolder.trim().replaceAll(RegExp(r'^/+|/+$'), ''));
      final remotePath = '$folder/courses.json';
      Uint8List? remoteBytes;
      try {
        final downloadRes = await client.downloadBytesConditional(remotePath);
        remoteBytes = downloadRes.bytes;
      } on WebDavException catch (e) {
        if (e.statusCode == 404) {
          return (imported: false, settings: null);
        }
        rethrow;
      }
      if (remoteBytes == null || remoteBytes.isEmpty) {
        return (imported: false, settings: null);
      }
      final decoded = jsonDecode(utf8.decode(remoteBytes));
      if (decoded is! Map<String, dynamic>) {
        return (imported: false, settings: null);
      }
      final rawList = decoded['courses'];
      final remoteCourses = rawList is List
          ? rawList
              .whereType<Map>()
              .map((e) => CourseItem.fromJson(Map<String, dynamic>.from(e)))
              .where((c) => c.id.isNotEmpty)
              .toList()
          : <CourseItem>[];
      final remoteSettings = decoded['settings'] is Map
          ? CourseTableSettings.fromJson(
              Map<String, dynamic>.from(decoded['settings'] as Map),
            )
          : null;
      final rawArchives = decoded['semesterArchives'];
      final remoteArchives = rawArchives is List
          ? rawArchives
              .whereType<Map>()
              .map((e) =>
                  CourseSemesterArchive.fromJson(Map<String, dynamic>.from(e)))
              .where((a) => a.id.isNotEmpty)
              .toList()
          : <CourseSemesterArchive>[];

      if (remoteCourses.isEmpty &&
          remoteArchives.isEmpty &&
          (remoteSettings == null || remoteSettings.isDefaultUntouched)) {
        return (imported: false, settings: null);
      }

      final localCourses = await db.getAllCourses(includeDeleted: true);
      final localArchives = await CourseSemesterStore.loadAll();

      final mergedCourses = mergeByUpdatedAt<CourseItem>(
        local: localCourses,
        remote: remoteCourses,
        getId: (c) => c.id,
        getUpdatedAt: (c) => c.updatedAt,
      );
      final mergedSettings = (remoteSettings != null &&
              remoteSettings.updatedAt.isAfter(localSettings.updatedAt))
          ? remoteSettings
          : localSettings;
      final mergedArchives =
          CourseSemesterStore.mergeArchives(localArchives, remoteArchives);

      if (mergedCourses.isNotEmpty) {
        await db.upsertCourses(mergedCourses);
      }
      if (mergedArchives.isNotEmpty) {
        await CourseSemesterStore.replaceAll(mergedArchives);
      }
      return (imported: true, settings: mergedSettings);
    } catch (_) {
      return (imported: false, settings: null);
    } finally {
      client.close();
    }
  }

  /// Manual-only WebDAV sync for courses & timetable settings (`courses.json`).
  /// Kept separate from tasks so courses never trigger background auto-sync
  /// traffic on free WebDAV plans.
  Future<({bool success, String message, CourseTableSettings? settings, bool dataChanged})>
      syncCourses(
    WebDavConfig config,
    CourseTableSettings localSettings,
  ) async {
    final rng = Random();
    var res = await _syncCoursesOnce(config, localSettings);
    for (var attempt = 1; attempt <= 2; attempt++) {
      if (res.success || !_isRetryableStatus(res.statusCode)) break;
      final delay = computeRetryDelay(
        attempt,
        retryAfterSeconds: res.retryAfterSeconds,
        statusCode: res.statusCode,
        jitterMs: rng.nextInt(300),
      );
      await Future<void>.delayed(delay);
      res = await _syncCoursesOnce(config, res.settings ?? localSettings);
    }
    return (
      success: res.success,
      message: res.message,
      settings: res.settings,
      dataChanged: res.dataChanged,
    );
  }

  Future<
      ({
        bool success,
        String message,
        CourseTableSettings? settings,
        bool dataChanged,
        int? statusCode,
        int? retryAfterSeconds,
      })> _syncCoursesOnce(
    WebDavConfig config,
    CourseTableSettings localSettings,
  ) async {
    if (!config.isConfigured) {
      return (
        success: false,
        message: tr('未配置 WebDAV 同步信息', 'WebDAV is not configured'),
        settings: null,
        dataChanged: false,
        statusCode: null,
        retryAfterSeconds: null,
      );
    }
    final client = createClient != null
        ? createClient!()
        : WebDavClient(
            baseUrl: config.serverUrl,
            username: config.username,
            password: config.password,
          );
    try {
      final folder = WebDavConfig.folderOrDefault(
          config.remoteFolder.trim().replaceAll(RegExp(r'^/+|/+$'), ''));
      final remotePath =
          folder.isEmpty ? 'courses.json' : '$folder/courses.json';
      if (folder.isNotEmpty) {
        await client.ensureDirectory(folder);
      }

      final localCourses = await db.getAllCourses(includeDeleted: true);
      final localArchives = await CourseSemesterStore.loadAll();
      List<CourseItem> remoteCourses = [];
      List<CourseSemesterArchive> remoteArchives = [];
      CourseTableSettings? remoteSettings;
      Uint8List? remoteBytes;
      String? remoteEtag;
      String? remoteRaw;

      try {
        final downloadRes = await client.downloadBytesConditional(remotePath);
        remoteBytes = downloadRes.bytes;
        remoteEtag = downloadRes.etag;
        if (remoteBytes != null && remoteBytes.isNotEmpty) {
          remoteRaw = utf8.decode(remoteBytes);
          final decoded = jsonDecode(remoteRaw);
          if (decoded is Map<String, dynamic>) {
            final rawList = decoded['courses'];
            if (rawList is List) {
              remoteCourses = rawList
                  .whereType<Map>()
                  .map((e) => CourseItem.fromJson(Map<String, dynamic>.from(e)))
                  .toList();
            }
            if (decoded['settings'] is Map) {
              remoteSettings = CourseTableSettings.fromJson(
                Map<String, dynamic>.from(decoded['settings'] as Map),
              );
            }
            final rawArchives = decoded['semesterArchives'];
            if (rawArchives is List) {
              remoteArchives = rawArchives
                  .whereType<Map>()
                  .map((e) => CourseSemesterArchive.fromJson(
                      Map<String, dynamic>.from(e)))
                  .where((a) => a.id.isNotEmpty)
                  .toList();
            }
          }
        }
      } on WebDavException catch (e) {
        if (e.statusCode != 404) rethrow;
      }

      final hasRemote = remoteBytes != null && remoteBytes.isNotEmpty;

      final mergedCourses = mergeByUpdatedAt<CourseItem>(
        local: localCourses,
        remote: remoteCourses,
        getId: (c) => c.id,
        getUpdatedAt: (c) => c.updatedAt,
      );

      final mergedSettings = (remoteSettings != null &&
              remoteSettings.updatedAt.isAfter(localSettings.updatedAt))
          ? remoteSettings
          : localSettings;

      final mergedArchives =
          CourseSemesterStore.mergeArchives(localArchives, remoteArchives);

      String canonical(
        List<CourseItem> list,
        CourseTableSettings s,
        List<CourseSemesterArchive> archives,
      ) {
        final sorted = [...list]..sort((a, b) => a.id.compareTo(b.id));
        final sortedArchives = [...archives]
          ..sort((a, b) => a.id.compareTo(b.id));
        return jsonEncode({
          'version': 2,
          'settings': s.toJson(),
          'courses': sorted.map((e) => e.toJson()).toList(),
          'semesterArchives': sortedArchives.map((e) => e.toJson()).toList(),
        });
      }

      final localJson = canonical(localCourses, localSettings, localArchives);
      final mergedJson =
          canonical(mergedCourses, mergedSettings, mergedArchives);
      final remoteCanonical = remoteRaw == null
          ? ''
          : canonical(
              remoteCourses,
              remoteSettings ?? localSettings,
              remoteArchives,
            );

      final localChanged = localJson != mergedJson;
      final needUpload = remoteRaw == null || remoteCanonical != mergedJson;
      if (needUpload) {
        final tag = remoteEtag?.trim();
        final hasStrongEtag = hasRemote &&
            tag != null &&
            RegExp(r'^"[^"\x00-\x20\x7f]*"$').hasMatch(tag);
        final payloadBytes = Uint8List.fromList(utf8.encode(mergedJson));

        if (!hasRemote) {
          await client.uploadBytes(
            remotePath,
            payloadBytes,
            contentType: 'application/json; charset=utf-8',
            createOnly: true,
          );
        } else if (hasStrongEtag) {
          await client.uploadBytes(
            remotePath,
            payloadBytes,
            contentType: 'application/json; charset=utf-8',
            ifMatch: tag,
          );
        } else {
          final lock = await client.lockExisting(remotePath);
          try {
            final fresh = await client.downloadBytesConditional(remotePath);
            if (fresh.bytes == null ||
                sha256.convert(fresh.bytes!) != sha256.convert(remoteBytes)) {
              throw WebDavException(
                tr('云端课表已变化，正在重新合并', 'Remote timetable changed. Merging again.'),
                statusCode: 412,
              );
            }
            await client.uploadBytes(
              remotePath,
              payloadBytes,
              contentType: 'application/json; charset=utf-8',
              lockToken: lock,
            );
          } finally {
            if (lock != null) await client.releaseLock(remotePath, lock);
          }
        }
      }

      if (localChanged) {
        await db.upsertCourses(mergedCourses);
        await CourseSemesterStore.replaceAll(mergedArchives);
      }

      final activeCount = mergedCourses.where((c) => !c.isDeleted).length;
      return (
        success: true,
        message: needUpload || localChanged
            ? tr('课表同步成功（共 $activeCount 门课）',
                'Courses synced ($activeCount courses)')
            : tr('课表已是最新（共 $activeCount 门课）',
                'Courses up to date ($activeCount courses)'),
        settings: mergedSettings,
        dataChanged: localChanged,
        statusCode: null,
        retryAfterSeconds: null,
      );
    } catch (e) {
      return (
        success: false,
        message: tr('课表同步失败：$e', 'Course sync failed: $e'),
        settings: null,
        dataChanged: false,
        statusCode: e is WebDavException ? e.statusCode : null,
        retryAfterSeconds: e is WebDavException ? e.retryAfterSeconds : null,
      );
    } finally {
      client.close();
    }
  }
}
