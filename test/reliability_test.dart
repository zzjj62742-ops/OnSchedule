import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:onschedule/services/backup.dart';
import 'package:onschedule/services/sync_history.dart';
import 'package:onschedule/services/sync_service.dart';
import 'package:onschedule/services/settings_service.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/models/attachment_item.dart';
import 'package:onschedule/widgets/focus_timer.dart';

void main() {
  test('HTTP credentials stay on loopback only', () {
    expect(WebDavConfig.safeEndpoint('http://localhost:8080/'), isTrue);
    expect(WebDavConfig.safeEndpoint('http://localhost.example.org/'), isFalse);
    expect(WebDavConfig.safeEndpoint('http://192.168.1.5/'), isFalse);
    expect(WebDavConfig.safeEndpoint('https://example.org/'), isTrue);
  });
  final now = DateTime.utc(2026, 1, 30);
  test(
      'offline edits retain loser, ignore single-sided changes and isolate accounts',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final h = SyncHistory(prefs, const WebDavConfig());
    final t = TaskItem(
        id: 'a', title: '初稿', listId: 'inbox', createdAt: now, updatedAt: now);
    final local = t.copyWith(title: '电脑');
    final remote =
        t.copyWith(notes: '手机', updatedAt: now.add(const Duration(minutes: 1)));
    await h.checkpoint([t]);
    final slow =
        local.copyWith(updatedAt: now.subtract(const Duration(days: 2)));
    expect(h.merge([slow], [t]).single.title, slow.title);
    expect(h.merge([t], [slow]).single.title, slow.title);
    expect(await h.preserve([local], [t]), 0);
    expect(await h.preserve([local], [remote]), 1);
    expect(await h.preserve([local], [remote]), 0);
    expect(h.versions.single.title, '电脑');
    expect(SyncHistory(prefs, const WebDavConfig(username: 'other')).versions,
        isEmpty);
    expect(await h.preserve([local], [remote.copyWith(updatedAt: now)]), 1);
    expect(h.versions.first.notes, '手机');
    await h.resolve(h.pending.first);
    await prefs.reload();
    final reopened = SyncHistory(prefs, const WebDavConfig());
    expect(reopened.versions.single.title, '电脑');
    await reopened.resolve(reopened.pending.single);
    expect(await reopened.preserve([local], [remote]), 0);
    expect(reopened.pending, isEmpty);
    expect(
        await reopened.preserve([local.copyWith(title: '新修改')], [remote]), 1);
    expect(reopened.versions.single.title, '新修改');
  });

  test('repeat rules skip weekends and clamp leap days', () {
    expect(RepeatRule.weekdays.nextOccurrence(now), DateTime.utc(2026, 2, 2));
    expect(RepeatRule.monthly.nextOccurrence(DateTime(2024, 1, 31)),
        DateTime(2024, 2, 29));
    expect(RepeatRule.yearly.nextOccurrence(DateTime(2024, 2, 29)),
        DateTime(2025, 2, 28));
  });

  test('ZIP bytes, rollback, legacy JSON and missing attachments', () async {
    final dir = await Directory.systemTemp.createTemp('onschedule-test-');
    addTearDown(() => dir.delete(recursive: true));
    Future<File> lookup(String name) async => File('${dir.path}/$name');
    final file = await lookup('abc.bin');
    final item = AttachmentItem(
        id: 'abc',
        taskId: 't',
        fileName: '样例.bin',
        remoteName: 'abc.bin',
        fileSize: 3,
        isImage: false,
        createdAt: now,
        updatedAt: now);
    final data = jsonEncode({
      'lists': [],
      'tasks': [],
      'attachments': [item.toJson()]
    });
    expect(
        Backup.read(Uint8List.fromList(utf8.encode(data)), zipped: false).files,
        isEmpty);
    await expectLater(Backup.pack(data, lookup), throwsFormatException);
    await expectLater(
        Backup.pack(data.replaceAll('abc.bin', '../abc.bin'), lookup),
        throwsFormatException);
    await file.writeAsBytes([0, 41, 255]);
    final zip = Backup.read(await Backup.pack(data, lookup), zipped: true);
    await file.delete();
    await expectLater(zip.restore(lookup, () async => throw StateError('db')),
        throwsStateError);
    expect(await file.exists(), isFalse);
    await zip.restore(lookup, () async {});
    expect(await file.readAsBytes(), [0, 41, 255]);
    await file.writeAsBytes([1]);
    await expectLater(zip.restore(lookup, () async {}), throwsFormatException);
    expect(await file.readAsBytes(), [1]);
  });
  test('focus uses wall clock and finishes only once after sleep', () {
    final clock = FocusClock();
    addTearDown(clock.dispose);
    int ended = 0;
    clock.onEnd = () => ended++;
    clock.toggle();
    final end = clock.deadline!;
    clock.tick(end.add(const Duration(minutes: 3)));
    clock.tick(end.add(const Duration(minutes: 4)));
    expect(ended, 1);
    expect(clock.started, isFalse);
    expect(clock.label, '25:00');
  });

  test('Backup.read rejects traversal paths and suspicious compression ratio',
      () {
    final badArchive = Archive()
      ..addFile(ArchiveFile('../evil.txt', 3, [1, 2, 3]));
    final badZip = Uint8List.fromList(ZipEncoder().encode(badArchive)!);
    expect(() => Backup.read(badZip, zipped: true), throwsFormatException);

    // High-compression zip bomb guard (1.5 MiB of zeros compresses to a few KB)
    final zeros = Uint8List(1500 * 1024);
    final bombArchive = Archive()
      ..addFile(ArchiveFile('data.json', zeros.length, zeros));
    final bombZip = Uint8List.fromList(ZipEncoder().encode(bombArchive)!);
    expect(() => Backup.read(bombZip, zipped: true), throwsFormatException);
  });

  test('SyncService.computeRetryDelay respects Retry-After and backoff', () {
    expect(
      SyncService.computeRetryDelay(1, retryAfterSeconds: 5),
      const Duration(seconds: 5),
    );
    expect(
      SyncService.computeRetryDelay(1, retryAfterSeconds: 99),
      const Duration(seconds: 30),
    );
    expect(
      SyncService.computeRetryDelay(1, statusCode: 412, jitterMs: 50),
      const Duration(milliseconds: 250),
    );
    expect(
      SyncService.computeRetryDelay(2, statusCode: 423, jitterMs: 0),
      const Duration(milliseconds: 2000),
    );
    expect(
      SyncService.computeRetryDelay(3, statusCode: 429, jitterMs: 100),
      const Duration(milliseconds: 4100),
    );
  });
}
