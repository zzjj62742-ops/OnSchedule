import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../language.dart';
import '../models/planning.dart';
import '../models/task_item.dart';
import '../services/ocr_service.dart';
import '../services/schedule_extractor.dart';
import '../services/windows_clipboard.dart';
import '../state/app_controller.dart';

Future<void> openTextImportDialog(
  BuildContext context,
  AppController controller, {
  String? initialText,
  String? initialImagePath,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _TextImportDialog(
      controller: controller,
      initialText: initialText,
      initialImagePath: initialImagePath,
    ),
  );
}

class _TextImportDialog extends StatefulWidget {
  final AppController controller;
  final String? initialText;
  final String? initialImagePath;

  const _TextImportDialog({
    required this.controller,
    this.initialText,
    this.initialImagePath,
  });

  @override
  State<_TextImportDialog> createState() => _TextImportDialogState();
}

class _TextImportDialogState extends State<_TextImportDialog> {
  final _inputCtrl = TextEditingController();
  List<ExtractedTaskDraft> _drafts = [];
  bool _busy = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    if (widget.initialText != null && widget.initialText!.trim().isNotEmpty) {
      _inputCtrl.text = widget.initialText!.trim();
      _drafts = ScheduleExtractor.extractFromText(
        _inputCtrl.text,
        DateTime.now(),
      );
    }
    if (widget.initialImagePath != null &&
        widget.initialImagePath!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _runOcr(widget.initialImagePath!);
      });
    }
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  void _parseNow() {
    setState(() {
      _status = null;
      _drafts = ScheduleExtractor.extractFromText(
        _inputCtrl.text,
        DateTime.now(),
      );
      if (_drafts.isEmpty) {
        _status = tr('没有识别出有效日程，请补充文字后再试', 'No tasks found in text.');
      }
    });
  }

  Future<void> _pickImageAndOcr() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = res?.files.single.path;
    if (path == null || path.isEmpty) return;
    await _runOcr(path);
  }

  Future<void> _pasteClipboardImageAndOcr() async {
    if (!Platform.isWindows) return;
    final img = await WindowsClipboard.readImage();
    if (img == null || img.bytes.isEmpty) {
      setState(() => _status = tr('剪贴板中没有图片', 'No image in clipboard'));
      return;
    }
    final tmp = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}onschedule_ocr_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    try {
      await tmp.writeAsBytes(img.bytes, flush: true);
      await _runOcr(tmp.path);
    } finally {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
    }
  }

  Future<void> _runOcr(String path) async {
    setState(() {
      _busy = true;
      _status = tr('正在识别图片中的文字…', 'Recognizing text from image…');
    });
    final text = await OcrService.extractTextFromImage(path);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (text.isEmpty) {
        _status = tr(
          '未能从图片中提取到文字，可以试试粘贴文本',
          'Could not extract text from image. Try pasting text instead.',
        );
      } else {
        _inputCtrl.text = text;
        _drafts = ScheduleExtractor.extractFromText(text, DateTime.now());
        _status = tr(
          '已识别出 ${_drafts.length} 条候选任务',
          'Extracted ${_drafts.length} candidate task(s)',
        );
      }
    });
  }

  String _formatDue(DateTime due) {
    final local = due.toLocal();
    if (isDateOnlyDue(local)) {
      return DateFormat('M/d').format(local);
    }
    return DateFormat('M/d HH:mm').format(local);
  }

  Future<void> _importSelected() async {
    final chosen = _drafts
        .where((d) => d.selected && d.title.trim().isNotEmpty)
        .toList();
    if (chosen.isEmpty) return;
    setState(() => _busy = true);
    for (final d in chosen) {
      await widget.controller.createTask(
        title: d.title.trim(),
        notes: d.notes.trim(),
        priority: d.priority,
        dueDate: d.dueDate,
        reminderAt: d.reminderAt,
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr('已一键导入 ${chosen.length} 条任务', 'Imported ${chosen.length} task(s)'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final selectedCount = _drafts.where((d) => d.selected).length;

    return AlertDialog(
      title: Text(tr('文本 / 截图一键转任务', 'Extract tasks from text / image')),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _inputCtrl,
                maxLines: 5,
                minLines: 3,
                decoration: InputDecoration(
                  hintText: tr(
                    '粘贴群通知、多行待办，或点击下方识别截图…\n例如：\n明天下午3点 开组会\n周五前提交开题报告',
                    'Paste notice or multiple lines…',
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _parseNow,
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                    label: Text(tr('识别文本', 'Parse text')),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _pickImageAndOcr,
                    icon: const Icon(Icons.image_search_rounded, size: 18),
                    label: Text(tr('识别截图', 'Scan image')),
                  ),
                  if (Platform.isWindows)
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _pasteClipboardImageAndOcr,
                      icon: const Icon(Icons.content_paste_go_rounded, size: 18),
                      label: Text(tr('粘贴截图识别', 'Paste image')),
                    ),
                ],
              ),
              if (_busy) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
              ],
              if (_status != null) ...[
                const SizedBox(height: 8),
                Text(
                  _status!,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
              if (_drafts.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  tr('识别结果（可勾选和修改标题）', 'Detected tasks'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                for (var i = 0; i < _drafts.length; i++)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          value: _drafts[i].selected,
                          onChanged: (v) =>
                              setState(() => _drafts[i].selected = v ?? false),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextFormField(
                                initialValue: _drafts[i].title,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                                onChanged: (v) => _drafts[i].title = v,
                              ),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if (_drafts[i].dueDate != null)
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        _formatDue(_drafts[i].dueDate!),
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                                  if (_drafts[i].priority == TaskPriority.high)
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        tr('高优先级', 'High'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: cs.error,
                                        ),
                                      ),
                                    ),
                                  if (_drafts[i].notes.isNotEmpty)
                                    Text(
                                      _drafts[i].notes,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: (_busy || selectedCount == 0) ? null : _importSelected,
          child: Text(
            selectedCount == 0
                ? tr('导入任务', 'Import')
                : tr('导入 $selectedCount 项', 'Import $selectedCount'),
          ),
        ),
      ],
    );
  }
}
