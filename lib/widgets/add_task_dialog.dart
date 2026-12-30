import 'schedule_sheet.dart';
import '../models/workday.dart';
import 'priority_color.dart';
import 'package:onschedule/language.dart';
import '../services/windows_clipboard.dart';
import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import '../models/attachment_item.dart';
import '../models/custom_repeat.dart';
import '../models/task_item.dart';
import '../models/planning.dart';
import '../models/task_list.dart';
import '../state/app_controller.dart';
import '../services/reminder_service.dart';
import 'custom_repeat_dialog.dart';
import 'text_import_dialog.dart';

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
  final bool sheet;
  final TaskPriority? initialPriority;
  final DateTime? initialDueDate;
  final DateTime? initialReminderAt;
  final String? initialTitle;
  final String? initialNotes;

  const AddTaskDialog({
    this.sheet = false,
    this.initialPriority,
    this.initialDueDate,
    this.initialReminderAt,
    this.initialTitle,
    this.initialNotes,
    super.key,
    required this.controller,
  });

  @override
  State<AddTaskDialog> createState() => _AddTaskDialogState();
}

class _AddTaskDialogState extends State<AddTaskDialog> {
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  late String _listId;
  TaskPriority _priority = TaskPriority.none;
  bool _priorityPicked = false, _listPicked = false;
  bool _manualDue = false;
  DateTime? _dueDate;
  DateTime? _reminderAt;
  RepeatRule _repeatRule = RepeatRule.none;
  String? _repeatCustom;

  final List<_PendingAttachment> _pendingAttachments = [];
  bool _isDragging = false;
  bool _isPasting = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _listId = widget.controller.activeListId ?? TaskList.inboxId;
    if (widget.initialPriority != null) {
      _priority = widget.initialPriority!;
      _priorityPicked = true;
    }
    if (widget.initialTitle != null) {
      _titleCtrl.text = widget.initialTitle!;
    }
    if (widget.initialNotes != null) {
      _notesCtrl.text = widget.initialNotes!;
    }
    if (widget.initialDueDate != null) {
      _dueDate = widget.initialDueDate;
      _manualDue = true;
    } else if (widget.sheet ||
        widget.controller.activeSmartFilter == SmartFilter.today) {
      final now = DateTime.now();
      _dueDate = dateOnlyDue(now);
    }
    if (widget.initialReminderAt != null) {
      _reminderAt = widget.initialReminderAt;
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
    final time = await timeWheel(context, existing, alarm: forReminder);
    if (time == null || !mounted) return;
    final combined = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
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

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: widget.sheet ? FileType.image : FileType.any,
    );
    if (!mounted || result == null || result.files.isEmpty) return;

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

  Future<void> _pasteScreenshot() async {
    if (!Platform.isWindows || _isPasting) return;
    setState(() => _isPasting = true);

    final stamp = DateFormat('yyyyMMdd_HHmmss_SSS').format(DateTime.now());
    final tempPath =
        p.join(Directory.systemTemp.path, 'onschedule_clip_$stamp.png');
    final saved = await WindowsClipboard.pastePng(tempPath);
    if (!mounted) {
      if (saved) await File(tempPath).delete();
      return;
    }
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
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty || _isSubmitting) return;
    setState(() => _isSubmitting = true);

    final parsed = readEntry(title, DateTime.now(), widget.controller.lists);
    if (parsed.title.isEmpty) {
      setState(() => _isSubmitting = false);
      return;
    }
    final task = await widget.controller.createTask(
      title: parsed.title,
      listId: _listPicked ? _listId : parsed.list?.id ?? _listId,
      notes: _notesCtrl.text.trim(),
      priority: _priorityPicked || parsed.priority == TaskPriority.none
          ? _priority
          : parsed.priority,
      dueDate: _manualDue ? _dueDate : parsed.due ?? _dueDate,
      reminderAt: _reminderAt ?? (_manualDue ? null : parsed.reminder),
      repeatRule: _repeatRule,
      repeatCustom: _repeatRule == RepeatRule.custom ? _repeatCustom : null,
    );

    if (_pendingAttachments.isNotEmpty) {
      await widget.controller.addAttachmentsFromPaths(
        task.id,
        _pendingAttachments.map((e) => e.path).toList(),
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  Widget sheet(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = readEntry(
        _titleCtrl.text, DateTime.now(), widget.controller.lists,
        today: true);
    final due = _manualDue ? _dueDate : d.due;
    final selected = widget.controller.getListById(_listId);
    return Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                          controller: _titleCtrl,
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                              hintText: tr('准备做什么？', 'What needs doing?'),
                              border: InputBorder.none),
                          style: Theme.of(context).textTheme.titleMedium),
                      TextField(
                          controller: _notesCtrl,
                          minLines: 1,
                          maxLines: 4,
                          decoration: InputDecoration(
                              hintText: tr('描述', 'Description'),
                              border: InputBorder.none)),
                      if (_pendingAttachments.isNotEmpty)
                        Wrap(spacing: 6, children: [
                          for (final a in _pendingAttachments)
                            Stack(children: [
                              ClipRRect(
                                  borderRadius: BorderRadius.circular(9),
                                  child: Image.file(File(a.path),
                                      width: 68,
                                      height: 68,
                                      cacheWidth: 180,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          const Icon(Icons.broken_image))),
                              Positioned(
                                  right: 0,
                                  child: InkWell(
                                      onTap: () => setState(
                                          () => _pendingAttachments.remove(a)),
                                      child: const CircleAvatar(
                                          radius: 11,
                                          child: Icon(Icons.close, size: 16))))
                            ])
                        ]),
                      if (due != null)
                        Text(
                            DateFormat(isDateOnlyDue(due) ? 'M/d' : 'M/d HH:mm')
                                .format(due),
                            style: TextStyle(fontSize: 12, color: cs.primary)),
                      Row(children: [
                        IconButton(
                            tooltip: tr('日期', 'Date'),
                            onPressed: () async {
                              final r = await scheduleSheet(
                                  context,
                                  due,
                                  _manualDue ? _reminderAt : d.reminder,
                                  _repeatRule);
                              if (r != null && mounted) {
                                setState(() {
                                  _manualDue = true;
                                  _dueDate = r.due;
                                  _reminderAt = r.alarm;
                                  _repeatRule = r.repeat;
                                });
                              }
                            },
                            icon: const Icon(Icons.calendar_today_outlined,
                                size: 21)),
                        PopupMenuButton<TaskPriority>(
                            tooltip: tr('优先级', 'Priority'),
                            icon: Icon(Icons.outlined_flag,
                                color:
                                    (_priorityPicked ? _priority : d.priority)
                                        .color),
                            onSelected: (v) => setState(() {
                                  _priority = v;
                                  _priorityPicked = true;
                                }),
                            itemBuilder: (_) => [
                                  for (final p in TaskPriority.values.reversed)
                                    PopupMenuItem(
                                        value: p,
                                        child: Row(children: [
                                          Icon(Icons.outlined_flag,
                                              color: p.color),
                                          const SizedBox(width: 10),
                                          Text(p == TaskPriority.none
                                              ? p.label
                                              : tr('${p.label}优先级',
                                                  '${p.label} priority'))
                                        ]))
                                ]),
                        PopupMenuButton<String>(
                            tooltip: tr('清单', 'List'),
                            icon: Icon(Icons.list_alt_outlined,
                                color: (_listPicked
                                        ? selected
                                        : d.list ?? selected)
                                    ?.tint(context)),
                            onSelected: (v) => setState(() {
                                  _listId = v;
                                  _listPicked = true;
                                }),
                            itemBuilder: (_) => [
                                  for (final l in widget.controller.lists)
                                    CheckedPopupMenuItem(
                                        value: l.id,
                                        checked: l.id ==
                                            (_listPicked
                                                ? _listId
                                                : d.list?.id ?? _listId),
                                        child: Text(l.displayName))
                                ]),
                        IconButton(
                            tooltip: tr('图片', 'Images'),
                            onPressed: _pickFiles,
                            icon: const Icon(Icons.image_outlined)),
                        const Spacer(),
                        IconButton.filled(
                            onPressed: _isSubmitting || d.title.isEmpty
                                ? null
                                : _submit,
                            icon: const Icon(Icons.send_rounded))
                      ])
                    ]))));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.sheet) return sheet(context);
    final parsed = parseTask(_titleCtrl.text, DateTime.now());
    final lists = widget.controller.lists;
    final fmt = DateFormat(tr('M月d日 HH:mm', 'MMM d HH:mm'));
    String formatDue(DateTime d) =>
        isDateOnlyDue(d) ? DateFormat("M/d").format(d) : fmt.format(d);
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
              decoration: InputDecoration(
                hintText: tr('例如：明天下午3点开组会', 'Task title'),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _submit(),
            ),
            if (!_manualDue && parsed.due != null)
              Text(
                  tr('识别为 ${formatDue(parsed.due!)}  ${parsed.reminder != null && _reminderAt == null ? "到时提醒" : ""}',
                      'Due ${formatDue(parsed.due!)}'),
                  style: TextStyle(color: cs.primary)),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintMaxLines: 2,
                hintText: Platform.isWindows
                    ? tr('添加备注，或按 Ctrl+V 粘贴图片',
                        'Add notes or paste an image (Ctrl+V)')
                    : tr('添加备注…', 'Add notes…'),
                border: const OutlineInputBorder(),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text(
                  tr('附件（${_pendingAttachments.length}）',
                      'Attachments (${_pendingAttachments.length})'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                IconButton(
                    tooltip: tr('添加图片或文件', 'Add files'),
                    onPressed: _pickFiles,
                    icon: const Icon(Icons.add_rounded)),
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
                      ? tr('可将图片或文件拖到这里', 'Drop files here')
                      : tr('点 + 添加图片或文件', 'Tap + to add files'),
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
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.event, size: 16),
                  label: Text(
                    _dueDate == null
                        ? tr('截止时间', 'Due date')
                        : formatDue(_dueDate!),
                  ),
                  onPressed: () => _pickDateTime(forReminder: false),
                ),
                ActionChip(
                  avatar: const Icon(Icons.notifications_outlined, size: 16),
                  label: Text(
                    _reminderAt != null
                        ? fmt.format(_reminderAt!)
                        : (!_manualDue && parsed.reminder != null
                            ? tr('到时提醒', 'Remind when due')
                            : ReminderService.instance.autoLabel(
                                _manualDue ? _dueDate : parsed.due ?? _dueDate,
                                DateTime.now())),
                  ),
                  onPressed: () => _pickDateTime(forReminder: true),
                ),
                ActionChip(
                  avatar: const Icon(Icons.auto_fix_high_rounded, size: 16),
                  label: Text(tr('文本/截图识别', 'Extract')),
                  onPressed: () => openTextImportDialog(
                    context,
                    widget.controller,
                    initialText: _titleCtrl.text.trim(),
                  ),
                ),
                PopupMenuButton<RepeatRule>(
                  onSelected: (r) async {
                    if (r == RepeatRule.custom) {
                      final spec = await showCustomRepeatDialog(
                        context,
                        initial: CustomRepeatSpec.parse(_repeatCustom),
                      );
                      if (spec != null && mounted) {
                        setState(() {
                          _repeatRule = RepeatRule.custom;
                          _repeatCustom = spec.encode();
                        });
                      }
                      return;
                    }
                    setState(() {
                      _repeatRule = r;
                      _repeatCustom = null;
                    });
                  },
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
                    label: Text(
                      _repeatRule == RepeatRule.custom
                          ? (CustomRepeatSpec.parse(_repeatCustom)?.label ??
                              _repeatRule.label)
                          : _repeatRule.label,
                    ),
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
              decoration: InputDecoration(
                labelText: tr('所属清单', 'List'),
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
                            Icons.circle,
                            size: 16,
                            color: l.tint(context),
                          ),
                          const SizedBox(width: 8),
                          Text(l.displayName),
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
            unawaited(_pasteScreenshot());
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
      title: Text(tr('新建任务', 'New task')),
      content: content,
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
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
              : Text(tr('创建', 'Create')),
        ),
      ],
    );
  }
}
