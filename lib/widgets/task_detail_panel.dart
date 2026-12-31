import 'schedule_sheet.dart';
import '../models/planning.dart';
import 'priority_color.dart';
import 'task_context_menu.dart';
import '../services/file_drag.dart';
import 'package:onschedule/language.dart';
import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'attachment_menu.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';

import '../models/attachment_item.dart';
import '../models/custom_repeat.dart';
import '../models/task_item.dart';
import 'custom_repeat_dialog.dart';
import '../services/attachment_service.dart';
import '../state/app_controller.dart';
import '../services/built_in_alarm_service.dart';
import '../services/reminder_service.dart';
import 'image_viewer_page.dart';

class TaskDetailPanel extends StatefulWidget {
  final AppController controller;
  final TaskItem task;
  final bool isFullScreen;

  const TaskDetailPanel({
    super.key,
    required this.controller,
    required this.task,
    this.isFullScreen = false,
  });

  @override
  State<TaskDetailPanel> createState() => _TaskDetailPanelState();
}

class _TaskDetailPanelState extends State<TaskDetailPanel>
    with WidgetsBindingObserver {
  late TextEditingController _titleCtrl;
  late TextEditingController _notesCtrl;
  final _subtaskCtrl = TextEditingController();
  final _imagePageCtrl = PageController();
  int _currentImageIndex = 0;
  Timer? _saveDebounce;
  bool _isDraggingFile = false;
  bool _isDraggingOut = false;
  bool _isPastingImage = false;

  void _startDragOut(File file) {
    if (!Platform.isWindows || _isDraggingOut) return;
    if (!file.existsSync()) return;
    _isDraggingOut = true;
    try {
      dragFile(file.absolute.path);
    } finally {
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        _isDraggingOut = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    widget.controller.editFlushers.add(_flushCurrent);
    WidgetsBinding.instance.addObserver(this);
    _subtaskCtrl.text = widget.controller.subtaskDrafts[widget.task.id] ?? '';
    _titleCtrl = TextEditingController(text: widget.task.title);
    _notesCtrl = TextEditingController(text: widget.task.notes);
  }

  void _remember(TaskItem task) {
    final drafts = widget.controller.subtaskDrafts;
    if (_subtaskCtrl.text.isEmpty) {
      drafts.remove(task.id);
    } else {
      drafts[task.id] = _subtaskCtrl.text;
    }
    _flush(task);
  }

  @override
  void didUpdateWidget(covariant TaskDetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.task, next = widget.task;
    if (old.id != next.id) {
      _remember(old);
      _titleCtrl.text = next.title;
      _notesCtrl.text = next.notes;
      _subtaskCtrl.text = widget.controller.subtaskDrafts[next.id] ?? '';
      _currentImageIndex = 0;
      if (_imagePageCtrl.hasClients) _imagePageCtrl.jumpToPage(0);
    } else {
      if (old.title != next.title &&
          _titleCtrl.text != next.title &&
          (_saveDebounce == null || _titleCtrl.text == old.title)) {
        _titleCtrl.text = next.title;
      }
      if (old.notes != next.notes &&
          _notesCtrl.text != next.notes &&
          (_saveDebounce == null || _notesCtrl.text == old.notes)) {
        _notesCtrl.text = next.notes;
      }
    }
  }

  @override
  void dispose() {
    widget.controller.editFlushers.remove(_flushCurrent);
    _remember(widget.task);
    WidgetsBinding.instance.removeObserver(this);
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _subtaskCtrl.dispose();
    _imagePageCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _flush(widget.task);
  }

  void _flushCurrent() => _flush(widget.task);
  void _flush(TaskItem task) {
    if (_saveDebounce == null) return;
    _saveDebounce!.cancel();
    _saveDebounce = null;
    final title = _titleCtrl.text.trim();
    widget.controller.saveText(task.id,
        title: title.isNotEmpty && title != task.title ? title : null,
        notes: _notesCtrl.text != task.notes ? _notesCtrl.text : null);
  }

  Future<void> _submit(String id, String text) async {
    final ctrl = widget.controller;
    await ctrl.addSubtask(id, text);
    if (ctrl.subtaskDrafts[id] == text) ctrl.subtaskDrafts.remove(id);
    if (mounted && widget.task.id == id && _subtaskCtrl.text == text) {
      _subtaskCtrl.clear();
    }
  }

  void _scheduleTextSave() {
    _saveDebounce?.cancel();
    _saveDebounce =
        Timer(const Duration(milliseconds: 500), () => _flush(widget.task));
  }

  Future<void> _pickDateTime({required bool forReminder}) async {
    final id = widget.task.id;
    final t = widget.task;
    if (forReminder) {
      final day = await showDatePicker(
          context: context,
          initialDate: (t.reminderAt ?? t.dueDate ?? DateTime.now()).toLocal(),
          firstDate: DateTime(1900),
          lastDate: DateTime(2200));
      if (day == null || !mounted) return;
      final time =
          await timeWheel(context, t.reminderAt?.toLocal(), alarm: true);
      if (time == null || !mounted || widget.task.id != id) return;
      await widget.controller.updateTask(widget.task.copyWith(
          reminderAt:
              DateTime(day.year, day.month, day.day, time.hour, time.minute)
                  .toUtc()));
      return;
    }
    final result =
        await scheduleSheet(context, t.dueDate, t.reminderAt, t.repeatRule);
    if (result == null || !mounted || widget.task.id != id) return;
    await widget.controller.updateTask(widget.task.copyWith(
        dueDate: result.due?.toUtc(),
        clearDueDate: result.due == null,
        reminderAt: result.alarm?.toUtc(),
        clearReminderAt: result.alarm == null,
        repeatRule: result.repeat));
  }

  Future<void> _addAttachments({required bool imagesOnly}) async {
    final count = await widget.controller.pickAndAddAttachments(
      widget.task.id,
      imagesOnly: imagesOnly,
    );
    if (count > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('已添加 $count 个${imagesOnly ? '图片' : '文件'}附件',
              'Attachments added: $count')),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _pasteScreenshot() async {
    if (!Platform.isWindows || _isPastingImage) return;
    setState(() => _isPastingImage = true);
    final ok =
        await widget.controller.pasteClipboardImageAttachment(widget.task.id);
    if (mounted) {
      setState(() => _isPastingImage = false);
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('已从剪贴板粘贴截图为图片附件', 'Screenshot attached')),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _removeAttachment(AttachmentItem att) async {
    if (await confirmRemoval(context, att.fileName) && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      await widget.controller.deleteAttachment(att, offerUndo: () async {
        if (!messenger.mounted) return false;
        final result = await messenger
            .showSnackBar(SnackBar(
              content: Text(tr('已删除附件', 'Attachment removed')),
              action: SnackBarAction(label: tr('撤销', 'Undo'), onPressed: () {}),
            ))
            .closed;
        return result == SnackBarClosedReason.action;
      });
    }
  }

  Future<void> _openAttachment(
    AttachmentItem att, {
    List<AttachmentItem>? allImages,
  }) async {
    final file = await AttachmentService.instance.getLocalFile(att.remoteName);
    if (!await file.exists()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  tr('附件尚未下载到本地，请先点击同步', 'Sync to download this file first'))),
        );
      }
      return;
    }

    if (att.isImage && mounted) {
      final imageList = allImages ?? [att];
      final files = <File>[];
      final titles = <String>[];
      var initialIdx = 0;

      final validItems = <AttachmentItem>[];
      for (final item in imageList) {
        final f =
            await AttachmentService.instance.getLocalFile(item.remoteName);
        if (await f.exists()) {
          if (item.id == att.id) {
            initialIdx = files.length;
          }
          files.add(f);
          titles.add(item.fileName);
          validItems.add(item);
        }
      }
      if (files.isEmpty) {
        files.add(file);
        titles.add(att.fileName);
        validItems.add(att);
      }

      if (mounted) {
        await showDialog<void>(
          context: context,
          barrierColor: Colors.black87,
          builder: (_) => ImageViewerDialog(
            files: files,
            titles: titles,
            initialIndex: initialIdx,
            onCopy: Platform.isWindows
                ? (i) => _copyAttachment(validItems[i])
                : null,
            onSave: (i) => _saveAttachment(validItems[i]),
          ),
        );
      }
      return;
    }

    final result = await AttachmentService.instance.openAttachment(att);
    if (result.type != ResultType.done && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(tr(
                '无法打开文件：${result.message}', 'Cannot open: ${result.message}'))),
      );
    }
  }

  Future<void> _copyAttachment(AttachmentItem att) async {
    final ok =
        await AttachmentService.instance.copyAttachmentToWindowsClipboard(att);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? tr('已复制「${att.fileName}」，可直接 Ctrl+V 粘贴到微信/文档',
                    'Copied “${att.fileName}”. Paste with Ctrl+V.')
                : tr('复制失败，请确认附件已同步到本地', 'Copy failed. Sync first.'),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _saveAttachment(AttachmentItem att) async {
    final saved = await AttachmentService.instance.saveAttachmentAs(att);
    if (saved != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('已保存「${att.fileName}」', 'Saved “${att.fileName}”')),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _goToImagePage(int index, int total) {
    if (!_imagePageCtrl.hasClients) return;
    final target = index.clamp(0, total - 1);
    _imagePageCtrl.animateToPage(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  Future<void> _confirmDeleteTask() async {
    final isTrashed = widget.task.isTrashed;
    if (!isTrashed) {
      final ctrl = widget.controller;
      final task = widget.task;
      final messenger = ScaffoldMessenger.of(context);
      if (!await ctrl.flushEdits()) return;
      await ctrl.deleteTask(task);
      if (mounted && widget.isFullScreen) Navigator.of(context).pop();
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(
            content: Text(tr('已移入回收站', 'Moved to Trash')),
            action: SnackBarAction(
                label: tr('撤销', 'Undo'),
                onPressed: () => ctrl.restoreTasksBatch([task]))));
      }
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isTrashed
            ? tr('彻底删除任务', 'Delete forever')
            : tr('移入回收站', 'Move to Trash')),
        content: Text(
          isTrashed
              ? tr('确定要彻底删除「${widget.task.title}」及其所有附件吗？彻底删除后无法恢复。',
                  'Permanently delete “${widget.task.title}” and its files? This cannot be undone.')
              : tr('确定将「${widget.task.title}」移入回收站吗？可在回收站中恢复或彻底删除。',
                  'Move “${widget.task.title}” to Trash? You can restore it later.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr('取消', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(isTrashed
                ? tr('彻底删除', 'Delete forever')
                : tr('移入回收站', 'Move to Trash')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.deleteTask(widget.task);
      if (mounted && widget.isFullScreen) {
        Navigator.of(context).pop();
      }
    }
  }

  String _formatShortDateTime(DateTime utcDate) {
    final local = utcDate.toLocal();
    final now = DateTime.now();
    if (local.year == now.year) {
      return DateFormat(isDateOnlyDue(local) ? 'M/d' : 'M/d HH:mm')
          .format(local);
    }
    return DateFormat(isDateOnlyDue(local) ? 'yyyy/M/d' : 'yyyy/M/d HH:mm')
        .format(local);
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final subtasks = widget.controller.subtasksForTask(task.id);
    final attachments = widget.controller.attachmentsForTask(task.id);
    final images = attachments.where((a) => a.isImage).toList();
    final files = attachments.where((a) => !a.isImage).toList();
    final lists = widget.controller.lists;
    final cs = Theme.of(context).colorScheme;

    final body = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Top metadata bar: List + Spacer + Priority pill + Pin + Delete
        Row(
          children: [
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: lists.any((l) => l.id == task.listId)
                    ? task.listId
                    : (lists.isNotEmpty ? lists.first.id : null),
                isDense: true,
                items: lists
                    .map(
                      (l) => DropdownMenuItem(
                        value: l.id,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 16,
                              color: l.tint(context),
                            ),
                            const SizedBox(width: 6),
                            Text(l.displayName,
                                style: const TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    widget.controller.updateTask(task.copyWith(listId: v));
                  }
                },
              ),
            ),
            const Spacer(),
            PopupMenuButton<TaskPriority>(
              tooltip: tr('设置优先级', 'Priority'),
              onSelected: (p) =>
                  widget.controller.updateTask(task.copyWith(priority: p)),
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
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withAlpha(180),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.flag, size: 16, color: task.priority.color),
                    const SizedBox(width: 4),
                    Text(
                      task.priority.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (!task.isTrashed)
              IconButton(
                tooltip:
                    task.isPinned ? tr('取消置顶', 'Unpin') : tr('置顶任务', 'Pin'),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  task.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                  size: 20,
                  color:
                      task.isPinned ? cs.primary : cs.onSurface.withAlpha(160),
                ),
                onPressed: () => widget.controller.toggleTaskPinned(task),
              ),
            if (task.isTrashed)
              IconButton(
                tooltip: tr('从回收站恢复', 'Restore'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.restore_from_trash, color: Colors.green),
                onPressed: () async {
                  await widget.controller.restoreTasksBatch([task]);
                  if (mounted && widget.isFullScreen && context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            IconButton(
              tooltip: task.isTrashed
                  ? tr('彻底删除', 'Delete forever')
                  : tr('移入回收站', 'Move to Trash'),
              visualDensity: VisualDensity.compact,
              icon: _TrashCanIcon(
                size: 20,
                color: cs.onSurface.withAlpha(160),
              ),
              onPressed: _confirmDeleteTask,
            ),
          ],
        ),
        Divider(color: cs.outlineVariant.withAlpha(100), height: 20),

        // Title & Notes
        TextField(
          controller: _titleCtrl,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
          decoration: InputDecoration(
            hintText: tr('任务标题', 'Task title'),
            border: InputBorder.none,
          ),
          onChanged: (_) => _scheduleTextSave(),
        ),
        TextField(
          controller: _notesCtrl,
          maxLines: null,
          minLines: 3,
          decoration: InputDecoration(
            hintMaxLines: 2,
            hintText: Platform.isWindows
                ? tr('添加备注，或按 Ctrl+V 粘贴图片',
                    'Add notes or paste an image (Ctrl+V)')
                : tr('添加备注…', 'Add notes…'),
            border: InputBorder.none,
          ),
          onChanged: (_) => _scheduleTextSave(),
        ),
        const SizedBox(height: 8),

        // Date, Reminder, Repeat light pills (unified with priority pill)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _SchedulePill(
              icon: Icons.event_outlined,
              label: task.dueDate == null
                  ? tr('截止时间', 'Due date')
                  : _formatShortDateTime(task.dueDate!),
              isActive: task.dueDate != null,
              isAlert: task.isOverdue,
              onTap: () => _pickDateTime(forReminder: false),
              onClear: task.dueDate == null
                  ? null
                  : () => widget.controller
                      .updateTask(task.copyWith(clearDueDate: true)),
            ),
            _SchedulePill(
              icon: Icons.notifications_active_outlined,
              label: task.reminderAt == null
                  ? ReminderService.instance
                      .autoLabel(task.dueDate, task.createdAt)
                  : _formatShortDateTime(task.reminderAt!),
              isActive: task.reminderAt != null,
              onTap: () => _pickDateTime(forReminder: true),
              onClear: task.reminderAt == null
                  ? null
                  : () => widget.controller
                      .updateTask(task.copyWith(clearReminderAt: true)),
            ),
            PopupMenuButton<RepeatRule>(
              tooltip: tr('设置重复周期', 'Repeat'),
              onSelected: (r) async {
                if (r == RepeatRule.custom) {
                  final spec = await showCustomRepeatDialog(
                    context,
                    initial: CustomRepeatSpec.parse(task.repeatCustom),
                  );
                  if (spec != null && mounted) {
                    await widget.controller.updateTask(
                      task.copyWith(
                        repeatRule: RepeatRule.custom,
                        repeatCustom: spec.encode(),
                      ),
                    );
                  }
                  return;
                }
                await widget.controller.updateTask(
                  task.copyWith(repeatRule: r, clearRepeatCustom: true),
                );
              },
              itemBuilder: (_) => RepeatRule.values
                  .map(
                    (r) => PopupMenuItem(value: r, child: Text(r.label)),
                  )
                  .toList(),
              child: _SchedulePill(
                icon: Icons.repeat,
                label: task.repeatRule == RepeatRule.none
                    ? tr('不重复', 'Never')
                    : task.repeatDisplayLabel,
                isActive: task.repeatRule != RepeatRule.none,
              ),
            ),
            _SchedulePill(
              icon: task.isFixed ? Icons.lock_rounded : Icons.lock_open_rounded,
              label: task.isFixed
                  ? tr('固定时间', 'Fixed')
                  : tr('可调整', 'Flexible'),
              isActive: task.isFixed,
              onTap: () => widget.controller
                  .updateTask(task.copyWith(isFixed: !task.isFixed)),
            ),
            if (task.reminderAt != null)
              Builder(builder: (ctx) {
                final badge = widget.controller.alarmBadgeForTask(task);
                final (icon, label, active, onTap) = switch (badge) {
                  TaskAlarmBadgeState.activeScheduled => (
                      Icons.alarm_on_rounded,
                      tr('闹钟已生效', 'Alarm active'),
                      true,
                      null,
                    ),
                  TaskAlarmBadgeState.snoozed => (
                      Icons.snooze_rounded,
                      tr('稍后提醒中', 'Snoozed'),
                      true,
                      null,
                    ),
                  TaskAlarmBadgeState.firedToday => (
                      Icons.alarm_off_rounded,
                      tr('已响过', 'Fired'),
                      false,
                      null,
                    ),
                  TaskAlarmBadgeState.pendingFutureWindow => (
                      Icons.alarm_add_outlined,
                      tr('届时自动设闹钟', 'Auto-arms in window'),
                      false,
                      null,
                    ),
                  TaskAlarmBadgeState.missingPermission => (
                      Icons.warning_amber_rounded,
                      tr('待授权精确闹钟', 'Needs permission'),
                      true,
                      () async {
                        await ReminderService.instance
                            .requestExact(widget.controller.allTasks);
                        await widget.controller.refreshBuiltInAlarmsNow();
                      },
                    ),
                  TaskAlarmBadgeState.none => (
                      Icons.notifications_none_rounded,
                      tr('仅通知', 'Notify only'),
                      false,
                      null,
                    ),
                };
                return _SchedulePill(
                  icon: icon,
                  label: label,
                  isActive: active,
                  onTap: onTap ?? () {},
                );
              }),
          ],
        ),

        const SizedBox(height: 18),
        Divider(color: cs.outlineVariant.withAlpha(80), height: 1),
        const SizedBox(height: 14),

        // Subtasks section (clean borderless flow)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.checklist_rounded,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  subtasks.isEmpty
                      ? tr('子任务', 'Subtasks')
                      : tr(
                          '子任务 ${subtasks.where((s) => s.isCompleted).length}/${subtasks.length}',
                          'Subtasks ${subtasks.where((s) => s.isCompleted).length}/${subtasks.length}'),
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...subtasks.map(
              (sub) => _HoverableSubtaskRow(
                title: sub.title,
                isCompleted: sub.isCompleted,
                onToggle: () => widget.controller.toggleSubtask(sub),
                onDelete: () => widget.controller.deleteSubtask(sub),
              ),
            ),
            const SizedBox(height: 4),
            TextField(
              controller: _subtaskCtrl,
              decoration: InputDecoration(
                hintText: tr('添加子任务…', 'Add subtask…'),
                isDense: true,
                filled: true,
                fillColor: cs.surfaceContainerHighest.withAlpha(55),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _subtaskCtrl,
                  builder: (_, val, __) {
                    if (val.text.trim().isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: IconButton(
                        tooltip: tr('添加子任务', 'Add subtask'),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.add_circle_outline,
                          size: 20,
                          color: cs.primary,
                        ),
                        onPressed: () async {
                          if (_subtaskCtrl.text.trim().isEmpty) return;
                          final draft = _subtaskCtrl.text;
                          await _submit(task.id, draft);
                        },
                      ),
                    );
                  },
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: cs.primary,
                    width: 1.4,
                  ),
                ),
              ),
              onSubmitted: (v) async {
                if (v.trim().isEmpty) return;
                await _submit(task.id, v);
              },
            ),
          ],
        ),

        const SizedBox(height: 18),
        Divider(color: cs.outlineVariant.withAlpha(80), height: 1),
        const SizedBox(height: 14),

        // Attachments section (clean borderless flow)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.attach_file,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    attachments.isEmpty
                        ? tr('附件', 'Files')
                        : tr('附件 ${attachments.length}',
                            'Files ${attachments.length}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: tr('添加图片或文件', 'Add files'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _addAttachments(imagesOnly: false),
                  icon: Icon(
                    Icons.add_rounded,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (attachments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    Platform.isWindows
                        ? tr('可将图片或文件拖到这里', 'Drop files here')
                        : tr('点 + 添加图片或文件', 'Tap + to add files'),
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withAlpha(110),
                    ),
                  ),
                ),
              ),
            if (images.isNotEmpty) ...[
              Builder(
                builder: (context) {
                  final safeIdx =
                      _currentImageIndex.clamp(0, images.length - 1);
                  final isDesktop = Platform.isWindows ||
                      Platform.isMacOS ||
                      Platform.isLinux;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: 220,
                        child: Stack(
                          children: [
                            PageView.builder(
                              controller: _imagePageCtrl,
                              physics: isDesktop
                                  ? const NeverScrollableScrollPhysics()
                                  : const PageScrollPhysics(),
                              itemCount: images.length,
                              onPageChanged: (i) =>
                                  setState(() => _currentImageIndex = i),
                              itemBuilder: (_, idx) {
                                final img = images[idx];
                                return Center(
                                  child: FutureBuilder<File>(
                                    initialData: AttachmentService.instance
                                        .peekLocalFile(img.remoteName),
                                    future: AttachmentService.instance
                                        .getLocalFile(img.remoteName),
                                    builder: (_, snap) {
                                      return _HoverableImageCard(
                                        file: snap.data,
                                        onTap: () => _openAttachment(
                                          img,
                                          allImages: images,
                                        ),
                                        onDragOut: Platform.isWindows
                                            ? _startDragOut
                                            : null,
                                        onCopy: Platform.isWindows
                                            ? () => _copyAttachment(img)
                                            : null,
                                        onSave: () => _saveAttachment(img),
                                        onDelete: () =>
                                            _removeAttachment(img),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                            if (isDesktop && images.length > 1 && safeIdx > 0)
                              Positioned(
                                left: 0,
                                top: 36,
                                bottom: 36,
                                width: 48,
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _goToImagePage(
                                        safeIdx - 1, images.length),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: IconButton.filled(
                                          style: IconButton.styleFrom(
                                            backgroundColor: Colors.black45,
                                            foregroundColor: Colors.white,
                                            minimumSize: const Size(32, 32),
                                            padding: EdgeInsets.zero,
                                          ),
                                          tooltip: tr('上一张', 'Previous'),
                                          icon: const Icon(Icons.chevron_left,
                                              size: 22),
                                          onPressed: () => _goToImagePage(
                                              safeIdx - 1, images.length),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (isDesktop &&
                                images.length > 1 &&
                                safeIdx < images.length - 1)
                              Positioned(
                                right: 0,
                                top: 36,
                                bottom: 36,
                                width: 48,
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.click,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => _goToImagePage(
                                        safeIdx + 1, images.length),
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.only(right: 4),
                                        child: IconButton.filled(
                                          style: IconButton.styleFrom(
                                            backgroundColor: Colors.black45,
                                            foregroundColor: Colors.white,
                                            minimumSize: const Size(32, 32),
                                            padding: EdgeInsets.zero,
                                          ),
                                          tooltip: tr('下一张', 'Next'),
                                          icon: const Icon(Icons.chevron_right,
                                              size: 22),
                                          onPressed: () => _goToImagePage(
                                              safeIdx + 1, images.length),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (images.length > 1) ...[
                        const SizedBox(height: 6),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${safeIdx + 1} / ${images.length}',
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
            ],
            ...files.map(
              (att) => GestureDetector(
                onSecondaryTapUp: Platform.isWindows
                    ? (e) => attachmentMenu(
                        context, e.globalPosition, () => _copyAttachment(att),
                        save: () => _saveAttachment(att))
                    : null,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    border: Border.all(color: cs.outlineVariant.withAlpha(90)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.insert_drive_file_outlined,
                        color: cs.primary),
                    title: Text(
                      att.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      Platform.isWindows
                          ? att.formattedSize
                          : tr('${att.formattedSize} · 长按保存',
                              '${att.formattedSize} · Hold to save'),
                    ),
                    onTap: () => _openAttachment(att),
                    onLongPress:
                        !Platform.isWindows ? () => _saveAttachment(att) : null,
                    trailing: IconButton(
                      tooltip: tr('删除附件', 'Remove file'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => _removeAttachment(att),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );

    Widget wrappedBody = body;
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      wrappedBody = Focus(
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
          onDragEntered: (_) {
            if (_isDraggingOut) return;
            setState(() => _isDraggingFile = true);
          },
          onDragExited: (_) {
            if (_isDraggingFile) {
              setState(() => _isDraggingFile = false);
            }
          },
          onDragDone: (detail) async {
            if (_isDraggingOut) {
              if (_isDraggingFile) {
                setState(() => _isDraggingFile = false);
              }
              return;
            }
            setState(() => _isDraggingFile = false);
            final paths = detail.files
                .map((f) => f.path)
                .where((p) => p.isNotEmpty)
                .toList();
            if (paths.isEmpty) return;
            final count = await widget.controller
                .addAttachmentsFromPaths(widget.task.id, paths);
            if (count > 0 && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(tr('已拖入并添加 $count 个附件', 'Files added: $count')),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          },
          child: Stack(
            children: [
              body,
              if (_isDraggingFile)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      margin: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: cs.primary.withAlpha(28),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: cs.primary, width: 2),
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.file_upload_outlined,
                              size: 44,
                              color: cs.primary,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              tr('松开鼠标，将文件/图片添加到当前任务', 'Drop to attach files'),
                              style: TextStyle(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (widget.isFullScreen) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('任务详情', 'Task details'))),
        body: wrappedBody,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border(
          left: BorderSide(color: cs.outlineVariant.withAlpha(120)),
        ),
      ),
      child: wrappedBody,
    );
  }
}

class _HoverableImageCard extends StatefulWidget {
  final File? file;
  final VoidCallback onTap;
  final void Function(File file)? onDragOut;
  final VoidCallback? onCopy;
  final VoidCallback? onSave;
  final VoidCallback onDelete;

  const _HoverableImageCard({
    required this.file,
    required this.onTap,
    this.onDragOut,
    this.onCopy,
    this.onSave,
    required this.onDelete,
  });

  @override
  State<_HoverableImageCard> createState() => _HoverableImageCardState();
}

class _HoverableImageCardState extends State<_HoverableImageCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final file = widget.file;
    final fileExists = file != null && file.existsSync();

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SizedBox(
        width: 280,
        height: 220,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MouseRegion(
              cursor: widget.onDragOut != null && fileExists
                  ? SystemMouseCursors.grab
                  : SystemMouseCursors.click,
              child: GestureDetector(
                onTap: widget.onTap,
                onPanStart: widget.onDragOut != null && fileExists
                    ? (_) => widget.onDragOut!(file)
                    : null,
                onSecondaryTapUp: widget.onCopy == null
                    ? null
                    : (e) => attachmentMenu(
                        context, e.globalPosition, widget.onCopy!,
                        save: widget.onSave),
                onLongPress: Platform.isWindows ? null : widget.onSave,
                child: Container(
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withAlpha(110),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.outlineVariant.withAlpha(140),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: fileExists
                      ? Image.file(file, fit: BoxFit.contain)
                      : const Center(
                          child: Icon(Icons.cloud_download_outlined),
                        ),
                ),
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: AnimatedOpacity(
                opacity: (!Platform.isWindows || _hovered) ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 150),
                child: IgnorePointer(
                  ignoring: Platform.isWindows && !_hovered,
                  child: GestureDetector(
                    onTap: widget.onDelete,
                    child: Tooltip(
                      message: tr('删除图片', 'Delete image'),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrashCanIcon extends StatelessWidget {
  final double size;
  final Color color;

  const _TrashCanIcon({
    required this.size,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _TrashCanPainter(color),
      ),
    );
  }
}

class _TrashCanPainter extends CustomPainter {
  final Color color;

  const _TrashCanPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.085).clamp(1.4, 2.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Lid handle (top arch)
    final handle = Path()
      ..moveTo(w * 0.36, h * 0.24)
      ..lineTo(w * 0.36, h * 0.16)
      ..quadraticBezierTo(w * 0.36, h * 0.11, w * 0.42, h * 0.11)
      ..lineTo(w * 0.58, h * 0.11)
      ..quadraticBezierTo(w * 0.64, h * 0.11, w * 0.64, h * 0.16)
      ..lineTo(w * 0.64, h * 0.24);
    canvas.drawPath(handle, paint);

    // Lid horizontal bar
    canvas.drawLine(
      Offset(w * 0.14, h * 0.24),
      Offset(w * 0.86, h * 0.24),
      paint,
    );

    // Tapered bucket body with rounded bottom corners
    final body = Path()
      ..moveTo(w * 0.22, h * 0.24)
      ..lineTo(w * 0.27, h * 0.82)
      ..quadraticBezierTo(w * 0.28, h * 0.89, w * 0.35, h * 0.89)
      ..lineTo(w * 0.65, h * 0.89)
      ..quadraticBezierTo(w * 0.72, h * 0.89, w * 0.73, h * 0.82)
      ..lineTo(w * 0.78, h * 0.24);
    canvas.drawPath(body, paint);

    // Two vertical rib lines inside the bucket
    canvas.drawLine(
      Offset(w * 0.42, h * 0.41),
      Offset(w * 0.43, h * 0.73),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.58, h * 0.41),
      Offset(w * 0.57, h * 0.73),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _TrashCanPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SchedulePill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final bool isAlert;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  const _SchedulePill({
    required this.icon,
    required this.label,
    this.isActive = false,
    this.isAlert = false,
    this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bgColor = isAlert
        ? Colors.redAccent.withAlpha(24)
        : (isActive ? cs.primary.withAlpha(22) : Colors.transparent);
    final fgColor = isAlert
        ? Colors.redAccent
        : (isActive ? cs.primary : cs.onSurface.withAlpha(135));

    final content = Container(
      padding: EdgeInsets.only(
        left: 10,
        right: onClear != null ? 6 : 10,
        top: 6,
        bottom: 6,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: (!isActive && !isAlert)
            ? Border.all(color: cs.outlineVariant.withAlpha(110))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fgColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isActive ? FontWeight.w500 : FontWeight.w400,
              color: fgColor,
            ),
          ),
          if (onClear != null) ...[
            const SizedBox(width: 4),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onClear,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  Icons.close,
                  size: 14,
                  color: fgColor.withAlpha(180),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return content;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: content,
      ),
    );
  }
}

class _HoverableSubtaskRow extends StatefulWidget {
  final String title;
  final bool isCompleted;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  const _HoverableSubtaskRow({
    required this.title,
    required this.isCompleted,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  State<_HoverableSubtaskRow> createState() => _HoverableSubtaskRowState();
}

class _HoverableSubtaskRowState extends State<_HoverableSubtaskRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDesktop =
        Platform.isWindows || Platform.isMacOS || Platform.isLinux;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Checkbox(
          value: widget.isCompleted,
          onChanged: (_) => widget.onToggle(),
        ),
        title: Text(
          widget.title,
          style: TextStyle(
            decoration: widget.isCompleted ? TextDecoration.lineThrough : null,
            color: widget.isCompleted ? cs.onSurface.withAlpha(110) : null,
          ),
        ),
        trailing: AnimatedOpacity(
          opacity: (!isDesktop || _hovered) ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 140),
          child: IgnorePointer(
            ignoring: isDesktop && !_hovered,
            child: IconButton(
              tooltip: tr('删除子任务', 'Delete subtask'),
              icon: Icon(
                Icons.close,
                size: 16,
                color: cs.onSurface.withAlpha(140),
              ),
              onPressed: widget.onDelete,
            ),
          ),
        ),
      ),
    );
  }
}
