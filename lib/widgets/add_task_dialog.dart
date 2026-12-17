import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import '../models/attachment_item.dart';
import '../models/task_item.dart';
import '../models/planning.dart';
import '../models/task_list.dart';
import '../state/app_controller.dart';

class _PendingAttachment {
  final String path;
  final String displayName;
  final bool isImage;
  final bool isTempFile;

  const _PendingAttachment({
    required this.path,
    required this.displayName,
    required this.isImage,
    this.isTempFile = false,
  });
}

class AddTaskDialog extends StatefulWidget {
  final AppController controller;

  const AddTaskDialog({super.key, required this.controller});

  @override
  State<AddTaskDialog> createState() => _AddTaskDialogState();
}

class _AddTaskDialogState extends State<AddTaskDialog> {
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  late String _listId;
  TaskPriority _priority = TaskPriority.none;
  bool _manualDue = false;
  DateTime? _dueDate;
  DateTime? _reminderAt;
  RepeatRule _repeatRule = RepeatRule.none;

  final List<_PendingAttachment> _pendingAttachments = [];
  bool _isDragging = false;
  bool _isPasting = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _listId = widget.controller.activeListId ?? TaskList.inboxId;
    if (widget.controller.activeSmartFilter == SmartFilter.today) {
      final now = DateTime.now();
      _dueDate = DateTime(now.year, now.month, now.day, 18, 0);
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    for (final item in _pendingAttachments) {
      if (item.isTempFile) {
        try {
          final f = File(item.path);
          if (f.existsSync()) f.deleteSync();
        } catch (_) {}
      }
    }
    super.dispose();
  }

  Future<void> _pickDateTime({required bool forReminder}) async {
    final existing = forReminder ? _reminderAt : _dueDate;
    final initial = existing ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final defaultTime = existing != null
        ? TimeOfDay.fromDateTime(existing)
        : (forReminder
            ? const TimeOfDay(hour: 8, minute: 0)
            : const TimeOfDay(hour: 22, minute: 0));
    final time = await showTimePicker(
      context: context,
      initialTime: defaultTime,
    );
    final combined = DateTime(
      date.year,
      date.month,
      date.day,
      time?.hour ?? defaultTime.hour,
      time?.minute ?? defaultTime.minute,
    );
    setState(() {
      if (forReminder) {
        _reminderAt = combined;
      } else {
        _manualDue = true;
        _dueDate = combined;
      }
    });
  }

  Future<void> _pickFiles({required bool imagesOnly}) async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: imagesOnly ? FileType.image : FileType.any,
    );
    if (result == null || result.files.isEmpty) return;

    setState(() {
      for (final f in result.files) {
        if (f.path == null) continue;
        _pendingAttachments.add(
          _PendingAttachment(
            path: f.path!,
            displayName: f.name,
            isImage: AttachmentItem.detectIsImage(f.name),
          ),
        );
      }
    });
  }

  Future<void> _pasteScreenshot({bool silentIfNoImage = false}) async {
    if (!Platform.isWindows || _isPasting) return;
    setState(() => _isPasting = true);

    final stamp = DateFormat('yyyyMMdd_HHmmss_SSS').format(DateTime.now());
    final tempPath =
        p.join(Directory.systemTemp.path, 'tickflow_clip_$stamp.png');
    final escapedPath = tempPath.replaceAll("'", "''");
    final psScript = '''
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
if ([System.Windows.Forms.Clipboard]::ContainsImage()) {
  \$img = [System.Windows.Forms.Clipboard]::GetImage()
  if (\$null -ne \$img) {
    \$img.Save('$escapedPath', [System.Drawing.Imaging.ImageFormat]::Png)
    \$img.Dispose()
    Write-Output 'SAVED'
  }
}
''';

    var saved = false;
    try {
      final res = await Process.run(
        'powershell',
        ['-NoProfile', '-Sta', '-WindowStyle', 'Hidden', '-Command', psScript],
      );
      if (res.exitCode == 0 &&
          res.stdout.toString().contains('SAVED') &&
          File(tempPath).existsSync()) {
        saved = true;
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _isPasting = false;
      if (saved) {
        _pendingAttachments.add(
          _PendingAttachment(
            path: tempPath,
            displayName:
                '截图_${DateFormat('HHmmss').format(DateTime.now())}.png',
            isImage: true,
            isTempFile: true,
          ),
        );
      }
    });

    if (!saved && !silentIfNoImage) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('剪贴板里当前没有图片（先截图后再点粘贴或按 Ctrl+V）'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty || _isSubmitting) return;
    setState(() => _isSubmitting = true);

    final parsed = parseTask(title, DateTime.now());
    final task = await widget.controller.createTask(
      title: parsed.title,
      listId: _listId,
      notes: _notesCtrl.text.trim(),
      priority: _priority,
      dueDate: _manualDue ? _dueDate : parsed.due ?? _dueDate,
      reminderAt: _reminderAt ?? (_manualDue ? null : parsed.reminder),
      repeatRule: _repeatRule,
    );

    if (_pendingAttachments.isNotEmpty) {
      await widget.controller.addAttachmentsFromPaths(
        task.id,
        _pendingAttachments.map((e) => e.path).toList(),
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final parsed = parseTask(_titleCtrl.text, DateTime.now());
    final lists = widget.controller.lists;
    final fmt = DateFormat('M月d日 HH:mm');
    final cs = Theme.of(context).colorScheme;

    Widget content = SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleCtrl,
              onChanged: (_) => setState(() {}),
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '例如：明天下午3点开组会',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (!_manualDue && parsed.due != null)
              Text(
                  '识别为 ${fmt.format(parsed.due!)}  ${parsed.reminder != null && _reminderAt == null ? "到时提醒" : ""}',
                  style: TextStyle(color: cs.primary)),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: '备注描述（可选）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.event, size: 16),
                  label: Text(
                    _dueDate == null ? '截止时间' : fmt.format(_dueDate!),
                  ),
                  onPressed: () => _pickDateTime(forReminder: false),
                ),
                ActionChip(
                  avatar: const Icon(Icons.notifications_outlined, size: 16),
                  label: Text(
                    _reminderAt == null ? '定时提醒' : fmt.format(_reminderAt!),
                  ),
                  onPressed: () => _pickDateTime(forReminder: true),
                ),
                PopupMenuButton<RepeatRule>(
                  onSelected: (r) => setState(() => _repeatRule = r),
                  itemBuilder: (_) => RepeatRule.values
                      .map(
                        (r) => PopupMenuItem(
                          value: r,
                          child: Text(r.label),
                        ),
                      )
                      .toList(),
                  child: Chip(
                    avatar: const Icon(Icons.repeat, size: 16),
                    label: Text(_repeatRule.label),
                  ),
                ),
                PopupMenuButton<TaskPriority>(
                  onSelected: (p) => setState(() => _priority = p),
                  itemBuilder: (_) => TaskPriority.values
                      .map(
                        (p) => PopupMenuItem(
                          value: p,
                          child: Row(
                            children: [
                              Icon(Icons.flag, size: 16, color: p.color),
                              const SizedBox(width: 8),
                              Text(p.label),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  child: Chip(
                    avatar: Icon(Icons.flag, size: 16, color: _priority.color),
                    label: Text(_priority.label),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: lists.any((l) => l.id == _listId)
                  ? _listId
                  : (lists.isNotEmpty ? lists.first.id : null),
              decoration: const InputDecoration(
                labelText: '所属清单',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: lists
                  .map(
                    (l) => DropdownMenuItem(
                      value: l.id,
                      child: Row(
                        children: [
                          Icon(
                            Icons.folder_rounded,
                            size: 16,
                            color: l.color,
                          ),
                          const SizedBox(width: 8),
                          Text(l.name),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _listId = v);
              },
            ),
            const SizedBox(height: 12),

            // Direct Attachments section inside Create Task Dialog!
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text(
                  '附件（${_pendingAttachments.length}）',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (Platform.isWindows)
                      TextButton.icon(
                        onPressed: _isPasting ? null : () => _pasteScreenshot(),
                        icon:
                            const Icon(Icons.content_paste_outlined, size: 16),
                        label: const Text('粘贴截图'),
                      ),
                    TextButton.icon(
                      onPressed: () => _pickFiles(imagesOnly: true),
                      icon: const Icon(Icons.image_outlined, size: 16),
                      label: const Text('传图片'),
                    ),
                    TextButton.icon(
                      onPressed: () => _pickFiles(imagesOnly: false),
                      icon: const Icon(Icons.upload_file_outlined, size: 16),
                      label: const Text('传文件'),
                    ),
                  ],
                ),
              ],
            ),
            if (_pendingAttachments.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _isDragging ? cs.primary : cs.outlineVariant,
                    width: _isDragging ? 2 : 1,
                  ),
                  color: _isDragging ? cs.primary.withAlpha(20) : null,
                ),
                child: Text(
                  Platform.isWindows
                      ? '可直接拖入图片/文件，或按 Ctrl+V 粘贴截图'
                      : '可在此直接选择图片或文件，随任务一起创建',
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface.withAlpha(140),
                  ),
                  textAlign: TextAlign.center,
                ),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(_pendingAttachments.length, (i) {
                  final att = _pendingAttachments[i];
                  return InputChip(
                    avatar: att.isImage
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: Image.file(
                              File(att.path),
                              width: 22,
                              height: 22,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.image, size: 16),
                            ),
                          )
                        : const Icon(Icons.insert_drive_file_outlined,
                            size: 16),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(
                        att.displayName,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    onDeleted: () => setState(() {
                      final removed = _pendingAttachments.removeAt(i);
                      if (removed.isTempFile) {
                        try {
                          File(removed.path).deleteSync();
                        } catch (_) {}
                      }
                    }),
                  );
                }),
              ),
          ],
        ),
      ),
    );

    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      content = Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.keyV &&
              HardwareKeyboard.instance.isControlPressed) {
            unawaited(_pasteScreenshot(silentIfNoImage: true));
          }
          // Return ignored so TextFields always handle normal Ctrl+V text paste!
          return KeyEventResult.ignored;
        },
        child: DropTarget(
          onDragEntered: (_) => setState(() => _isDragging = true),
          onDragExited: (_) => setState(() => _isDragging = false),
          onDragDone: (detail) {
            setState(() {
              _isDragging = false;
              for (final f in detail.files) {
                if (f.path.isEmpty) continue;
                final name = p.basename(f.path);
                _pendingAttachments.add(
                  _PendingAttachment(
                    path: f.path,
                    displayName: name,
                    isImage: AttachmentItem.detectIsImage(name),
                  ),
                );
              }
            });
          },
          child: content,
        ),
      );
    }

    return AlertDialog(
      title: const Text('新建任务'),
      content: content,
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('创建'),
        ),
      ],
    );
  }
}
