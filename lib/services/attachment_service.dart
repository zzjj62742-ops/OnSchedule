import 'package:onschedule/language.dart';
import 'windows_clipboard.dart';
import 'storage_paths.dart';
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/attachment_item.dart';

class AttachmentService {
  AttachmentService._();
  AttachmentService.inDirectory(Directory directory)
      : _attachmentsDir = directory;
  static final AttachmentService instance = AttachmentService._();

  final _uuid = const Uuid();
  Directory? _attachmentsDir;

  @visibleForTesting
  void setAttachmentsDirForTest(Directory? dir) => _attachmentsDir = dir;

  Future<Directory> getAttachmentsDir() async {
    if (_attachmentsDir != null && await _attachmentsDir!.exists()) {
      return _attachmentsDir!;
    }
    final appDir = await getApplicationDocumentsDirectory();
    final dir =
        Directory(p.join(appDir.path, dataDirectoryName, 'attachments'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _attachmentsDir = dir;
    return dir;
  }

  File? peekLocalFile(String remoteName) {
    final dir = _attachmentsDir;
    if (dir == null) return null;
    final file = File(p.join(dir.path, checkedAttachmentName(remoteName)));
    if (FileSystemEntity.isLinkSync(file.path)) return null;
    return file;
  }

  Future<File> getLocalFile(String remoteName) async {
    final dir = await getAttachmentsDir();
    final file = File(p.join(dir.path, checkedAttachmentName(remoteName)));
    if (await FileSystemEntity.isLink(file.path)) {
      throw FormatException(tr('附件不能是链接', 'Attachments cannot be links'));
    }
    return file;
  }

  Future<List<AttachmentItem>> pickAttachments({
    required String taskId,
    bool imagesOnly = false,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: imagesOnly ? FileType.image : FileType.any,
    );
    if (result == null || result.files.isEmpty) return [];

    final created = <AttachmentItem>[];

    for (final picked in result.files) {
      final srcPath = picked.path;
      if (srcPath == null) continue;
      final srcFile = File(srcPath);
      if (!await srcFile.exists()) continue;

      final id = _uuid.v4();
      final ext = p.extension(picked.name).toLowerCase();
      final safeExt = ext.length <= 10 ? ext : '';
      final remoteName = '$id$safeExt';
      final destFile = await getLocalFile(remoteName);
      await srcFile.copy(destFile.path);

      final size = await destFile.length();
      final now = DateTime.now().toUtc();
      created.add(
        AttachmentItem(
          id: id,
          taskId: taskId,
          fileName: picked.name,
          remoteName: remoteName,
          fileSize: size,
          isImage: AttachmentItem.detectIsImage(picked.name),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    return created;
  }

  Future<List<AttachmentItem>> addFilesFromPaths({
    required String taskId,
    required List<String> paths,
  }) async {
    if (paths.isEmpty) return [];
    final created = <AttachmentItem>[];

    for (final srcPath in paths) {
      final srcFile = File(srcPath);
      if (!await srcFile.exists()) continue;

      final originalName = p.basename(srcPath);
      final id = _uuid.v4();
      final ext = p.extension(originalName).toLowerCase();
      final safeExt = ext.length <= 10 ? ext : '';
      final remoteName = '$id$safeExt';
      final destFile = await getLocalFile(remoteName);
      await srcFile.copy(destFile.path);

      final size = await destFile.length();
      final now = DateTime.now().toUtc();
      created.add(
        AttachmentItem(
          id: id,
          taskId: taskId,
          fileName: originalName,
          remoteName: remoteName,
          fileSize: size,
          isImage: AttachmentItem.detectIsImage(originalName),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    return created;
  }

  Future<AttachmentItem?> pasteImageFromWindowsClipboard({
    required String taskId,
  }) async {
    if (!Platform.isWindows) return null;
    final dir = await getAttachmentsDir();
    final id = _uuid.v4();
    final remoteName = '$id.png';
    final destPath = p.join(dir.path, remoteName);
    try {
      if (!await WindowsClipboard.pastePng(destPath)) return null;
      final file = File(destPath);
      if (!await file.exists()) return null;
      final size = await file.length();
      final now = DateTime.now().toUtc();
      final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      return AttachmentItem(
        id: id,
        taskId: taskId,
        fileName: '截图_$stamp.png',
        remoteName: remoteName,
        fileSize: size,
        isImage: true,
        createdAt: now,
        updatedAt: now,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDownloadedBytes(String remoteName, Uint8List bytes) async {
    final file = await getLocalFile(remoteName);
    await file.writeAsBytes(bytes, flush: true);
  }

  Future<void> deleteLocalFile(String remoteName) async {
    final file = await getLocalFile(remoteName);
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<OpenResult> openAttachment(AttachmentItem item) async {
    final file = await getLocalFile(item.remoteName);
    if (!await file.exists()) {
      return OpenResult(
          type: ResultType.fileNotFound,
          message: tr('文件尚未同步到本地', 'File not synced yet'));
    }
    return OpenFilex.open(file.path);
  }

  /// Save/export an attachment to a user-chosen location (Windows & Android).
  /// Returns the saved path (or 'saved' on Android SAF), or null if cancelled.
  Future<String?> saveAttachmentAs(AttachmentItem item) async {
    final srcFile = await getLocalFile(item.remoteName);
    if (!await srcFile.exists()) return null;

    if (Platform.isAndroid) {
      final bytes = await srcFile.readAsBytes();
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: tr('保存文件', 'Save file'),
        fileName: item.fileName,
        bytes: bytes,
      );
      return savedPath;
    }

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: tr('另存为', 'Save as'),
      fileName: item.fileName,
    );
    if (savePath == null || savePath.isEmpty) return null;
    await srcFile.copy(savePath);
    return savePath;
  }

  Future<void> cleanupClipboardTempFiles({
    Duration maxAge = const Duration(hours: 24),
  }) async {
    try {
      final tempDir =
          Directory(p.join(Directory.systemTemp.path, 'onschedule_clip_files'));
      if (!await tempDir.exists()) return;
      final cutoff = DateTime.now().subtract(maxAge);
      await for (final entity in tempDir.list()) {
        if (entity is File) {
          try {
            final stat = await entity.stat();
            if (stat.modified.isBefore(cutoff)) {
              await entity.delete();
            }
          } catch (_) {
            // Ignore locked or already-removed temp files
          }
        }
      }
    } catch (_) {}
  }

  /// Copy image (bitmap) or file (FileDropList) to Windows clipboard.
  Future<bool> copyAttachmentToWindowsClipboard(AttachmentItem item) async {
    if (!Platform.isWindows) return false;
    final srcFile = await getLocalFile(item.remoteName);
    if (!await srcFile.exists()) return false;

    try {
      unawaited(cleanupClipboardTempFiles());
      // Copy via a temp file with the original readable file name so pasting into WeChat/Explorer keeps the original name!
      final tempDir =
          Directory(p.join(Directory.systemTemp.path, 'onschedule_clip_files'));
      if (!await tempDir.exists()) {
        await tempDir.create(recursive: true);
      }
      final safeName = item.fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final namedCopy = File(p.join(tempDir.path, safeName));
      await srcFile.copy(namedCopy.path);
      return await WindowsClipboard.copy(namedCopy.path, image: item.isImage);
    } on FileSystemException {
      return false;
    }
  }
}
