import 'package:onschedule/language.dart';
import 'storage_paths.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import '../models/attachment_item.dart';

typedef FileLookup = Future<File> Function(String name);

class Backup {
  final String json;
  final Map<String, List<int>> files;
  final int count;
  Backup(this.json, this.files, this.count);

  static List<AttachmentItem> attachments(Map<String, dynamic> data) {
    if (data['lists'] is! List ||
        data['tasks'] is! List ||
        (data['app'] != null && data['app'] != 'OnSchedule')) {
      throw FormatException(tr('无效的如期清单备份', 'Invalid OnSchedule backup'));
    }
    final names = <String>{};
    return [
      for (final row in (data['attachments'] ?? []) as List)
        () {
          final item = AttachmentItem.fromJson(row);
          final name = item.remoteName;
          checkedAttachmentName(name);
          if (!names.add(name.toLowerCase())) {
            throw FormatException(
                tr('附件名无效或重复', 'Invalid or duplicate attachment name'));
          }
          return item;
        }()
    ];
  }

  static const limit = 128 * 1024 * 1024;
  static const maxEntries = 2000;
  static const maxCompressionRatio = 100;
  static Future<Uint8List> pack(String json, FileLookup lookup) async {
    final staging = await Directory.systemTemp.createTemp('onschedule-backup-');
    try {
      final output = File('${staging.path}/backup.zip');
      final archive = ZipFileEncoder()..create(output.path);
      try {
        var total = 0;
        void add(String path, List<int> bytes) {
          total += bytes.length;
          if (total > limit) {
            throw FormatException(
                tr('备份内容超过 128 MiB', 'Backup exceeds 128 MiB'));
          }
          archive.addArchiveFile(ArchiveFile(path, bytes.length, bytes));
        }

        add('data.json', utf8.encode(json));
        final hashes = <String, String>{};
        for (final item in attachments(jsonDecode(json))) {
          final name = item.remoteName;
          final file = await lookup(name);
          if (!await file.exists() || await file.length() != item.fileSize) {
            throw FormatException(tr('附件缺失或大小不符，请先同步：${item.fileName}',
                'Missing or incomplete file. Sync first: ${item.fileName}'));
          }
          if (total + item.fileSize > limit) {
            throw FormatException(
                tr('备份内容超过 128 MiB', 'Backup exceeds 128 MiB'));
          }
          total += item.fileSize;
          final modified = await file.lastModified();
          hashes[name] = (await sha256.bind(file.openRead()).first).toString();
          await archive.addFile(file, 'attachments/$name');
          if (modified != await file.lastModified() ||
              await file.length() != item.fileSize) {
            throw StateError(tr('附件已更改，请重新导出', 'File changed. Retry backup.'));
          }
        }
        add('manifest.json',
            utf8.encode(jsonEncode({'version': 1, 'sha256': hashes})));
      } finally {
        await archive.close();
      }
      return await output.readAsBytes();
    } finally {
      await staging.delete(recursive: true);
    }
  }

  static Backup read(Uint8List bytes, {required bool zipped}) {
    if (bytes.length > limit) {
      throw FormatException(
          tr('备份文件超过 128 MiB 限制', 'Backup exceeds 128 MiB'));
    }
    final files = <String, List<int>>{};
    Archive? zip;
    if (zipped) {
      zip = ZipDecoder().decodeBytes(bytes);
      if (zip.length > maxEntries) {
        throw FormatException(
            tr('备份文件包含过多条目', 'Backup contains too many entries'));
      }
      var total = 0;
      final names = <String>{};
      for (final entry in zip) {
        if (entry.name.startsWith('/') ||
            entry.name.startsWith('\\') ||
            entry.name.contains('..')) {
          throw FormatException(
              tr('备份包含非法路径：${entry.name}', 'Invalid path in backup'));
        }
        total += entry.size;
        if (entry.size < 0 ||
            entry.size > limit ||
            total > limit ||
            !names.add(entry.name)) {
          throw FormatException(
              tr('备份过大或包含重复文件', 'Oversized backup or duplicate files'));
        }
      }
      if (total > 1024 * 1024 &&
          bytes.isNotEmpty &&
          total > bytes.length * maxCompressionRatio) {
        throw FormatException(
            tr('备份压缩比异常，已拒绝恢复', 'Suspicious backup compression ratio'));
      }
    }
    List<int> extract(String name) {
      final file = zip!.findFile(name);
      if (file == null || !file.isFile) {
        throw FormatException(tr('备份缺少 $name', 'Missing file: $name'));
      }
      final content = file.content as List<int>;
      if (content.length > limit ||
          content.length != file.size ||
          getCrc32(content) != file.crc32) {
        throw FormatException(tr('文件损坏：$name', 'Damaged file: $name'));
      }
      return content;
    }

    final json = utf8.decode(zipped ? extract('data.json') : bytes);
    final data = jsonDecode(json) as Map<String, dynamic>;
    final items = attachments(data);
    if (zipped) {
      final manifest = jsonDecode(utf8.decode(extract('manifest.json')));
      if (manifest['version'] != 1) {
        throw FormatException(tr('不支持此备份版本', 'Unsupported backup version'));
      }
      for (final item in items) {
        final name = item.remoteName;
        final raw = extract('attachments/$name');
        if (raw.length != item.fileSize ||
            sha256.convert(raw).toString() != manifest['sha256'][name]) {
          throw FormatException(tr('附件校验失败：${item.fileName}',
              'Attachment verification failed: ${item.fileName}'));
        }
        files[name] = raw;
      }
    }
    return Backup(json, files, (data['tasks'] as List).length);
  }

  Future<void> restore(
      FileLookup lookup, Future<void> Function() commit) async {
    final created = <File>[];
    try {
      for (final entry in files.entries) {
        final file = await lookup(entry.key);
        if (await file.exists()) {
          if (await sha256.bind(file.openRead()).first !=
              sha256.convert(entry.value)) {
            throw FormatException(tr('本地已有不同内容的同名附件：${entry.key}',
                'Local file differs: ${entry.key}'));
          }
          continue;
        }
        final staging = await file.parent.createTemp('.restore-');
        try {
          final tmp = File('${staging.path}/content');
          await tmp.writeAsBytes(entry.value, flush: true);
          if (await file.exists()) {
            throw StateError('Attachment appeared during restore');
          }
          await tmp.rename(file.path);
          created.add(file);
        } finally {
          await staging.delete(recursive: true);
        }
      }
      await commit();
    } catch (_) {
      for (final file in created) {
        if (await file.exists()) await file.delete();
      }
      rethrow;
    }
  }
}
