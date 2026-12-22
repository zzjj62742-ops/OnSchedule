import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const dataDirectoryName = 'OnSchedule';
const databaseFileName = 'onschedule.db';
// Read-only migration source. Reuse its lock to avoid copying a live database.
const legacyBrand = 'TickFlow';
Directory instanceDirectory(Directory documents) {
  final old = Directory(p.join(documents.path, legacyBrand));
  if (File(p.join(old.path, 'tickflow.db')).existsSync()) return old;
  return Directory(p.join(documents.path, dataDirectoryName));
}

Future<void> migrateWindowsSettings() async {
  final target = await getApplicationSupportDirectory();
  final old =
      Directory(p.join(target.parent.parent.path, 'com.tickflow', 'tickflow'));
  await copySettings(old, target);
}

Future<void> copySettings(Directory old, Directory target) async {
  final marker = File(p.join(target.path, '.settings-migrated'));
  if (await marker.exists() || !await old.exists()) return;
  for (final name in [
    'flutter_secure_storage.dat',
    'shared_preferences.json'
  ]) {
    final source = File(p.join(old.path, name));
    final dest = File(p.join(target.path, name));
    if (!await source.exists() || await dest.exists()) continue;
    final temp = await target.createTemp('migration-');
    try {
      final file = await source.copy(p.join(temp.path, name));
      if (!await dest.exists()) await file.rename(dest.path);
    } finally {
      await temp.delete(recursive: true);
    }
  }
  await marker.create();
}

Future<void> migrateLocalData() async {
  if (Platform.isWindows) {
    await copyLegacyStore(await getApplicationDocumentsDirectory());
  }
}

Future<void> copyLegacyStore(Directory documents) async {
  final old = Directory(p.join(documents.path, legacyBrand));
  final target = Directory(p.join(documents.path, dataDirectoryName));
  final source = File(p.join(old.path, 'tickflow.db'));
  if (!await source.exists() ||
      await File(p.join(target.path, databaseFileName)).exists()) {
    return;
  }
  await target.create(recursive: true);
  final incoming = await target.createTemp('migration-');
  try {
    final attachments = Directory(p.join(old.path, 'attachments'));
    if (await attachments.exists()) {
      final dest = await Directory(p.join(target.path, 'attachments')).create();
      await for (final entry in attachments.list(followLinks: false)) {
        if (entry is! File) continue;
        final name = p.basename(entry.path);
        final file = File(p.join(dest.path, name));
        if (await file.exists()) {
          if (await file.length() != await entry.length()) {
            throw FileSystemException(
                'Attachment migration conflict', file.path);
          }
          continue;
        }
        await (await entry.copy(p.join(incoming.path, name))).rename(file.path);
      }
    }
    // Publish the database last. Interrupted migrations retry on next launch.
    for (final suffix in ['-journal', '-wal', '']) {
      final file = File(source.path + suffix);
      if (await file.exists()) {
        final name = databaseFileName + suffix;
        await (await file.copy(p.join(incoming.path, name)))
            .rename(p.join(target.path, name));
      }
    }
  } finally {
    await incoming.delete(recursive: true);
  }
}

String checkedAttachmentName(String name) {
  final stem = name.split('.').first.toUpperCase();
  if (!RegExp(r'^[a-zA-Z0-9_-]+(?:\.[^\\/:*?"<>|\x00-\x1f]+)?$')
          .hasMatch(name) ||
      name.contains('..') ||
      name.endsWith('.') ||
      name.endsWith(' ') ||
      RegExp(r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$').hasMatch(stem)) {
    throw const FormatException('无效的附件文件名');
  }
  return name;
}
