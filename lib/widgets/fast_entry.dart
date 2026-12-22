import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../language.dart';
import '../models/planning.dart';
import '../models/task_item.dart';
import '../models/workday.dart';
import '../state/app_controller.dart';
import 'add_task_dialog.dart';

class FastEntry extends StatefulWidget {
  const FastEntry({super.key, required this.ctrl, required this.input});
  final AppController ctrl;
  final TextEditingController input;
  @override
  State<FastEntry> createState() => _FastEntryState();
}

class _FastEntryState extends State<FastEntry> {
  final focus = FocusNode();
  final ignored = <String>{};
  bool busy = false;
  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  EntryDraft read() =>
      readEntry(widget.input.text, DateTime.now(), widget.ctrl.lists,
          today: widget.ctrl.activeSmartFilter == SmartFilter.today,
          ignored: ignored);
  Future<void> submit(String raw) async {
    final d = read();
    if (busy || d.title.isEmpty) return;
    busy = true;
    try {
      await widget.ctrl.createTask(
          title: d.title,
          dueDate: d.due,
          reminderAt: d.reminder,
          priority: d.priority,
          listId: d.list?.id);
      if (!mounted) return;
      if (widget.input.text == raw) {
        setState(() {
          widget.input.clear();
          ignored.clear();
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('保存失败，请重试', 'Save failed. Try again.'))));
      }
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = read();
    final due = d.due;
    final cs = Theme.of(context).colorScheme;
    Widget chip(String id, String label, IconData icon) => InputChip(
        label: Text(label),
        avatar: Icon(icon, size: 15),
        deleteIcon: const Icon(Icons.close, size: 14),
        backgroundColor: cs.primaryContainer.withAlpha(95),
        side: BorderSide.none,
        visualDensity: VisualDensity.compact,
        onDeleted: () => setState(() => ignored.add(id)));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(
          controller: widget.input,
          focusNode: focus,
          onChanged: (value) => setState(() {
                if (value.isEmpty) ignored.clear();
              }),
          onEditingComplete: () {},
          onSubmitted: submit,
          decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: cs.surfaceContainerHighest.withAlpha(80),
              hintText: tr('添加任务，试试「明天9点 开会 !1」', 'Add a task  ·  !1  #list'),
              hintStyle: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: cs.onSurfaceVariant),
              prefixIcon: Icon(Icons.add, size: 20, color: cs.primary),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none),
              suffixIcon: IconButton(
                  tooltip: tr('详细新建任务 (Ctrl+N)', 'New task (Ctrl+N)'),
                  icon: const Icon(Icons.tune, size: 19),
                  onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) =>
                          AddTaskDialog(controller: widget.ctrl))))),
      if (widget.input.text.trim().isNotEmpty)
        Wrap(spacing: 5, children: [
          if (due != null)
            chip('date', DateFormat('M/d').format(due),
                Icons.calendar_today_outlined),
          if (due != null && !isDateOnlyDue(due))
            chip('time', DateFormat('HH:mm').format(due), Icons.schedule),
          if (d.priority != TaskPriority.none)
            chip('priority', d.priority.label, Icons.flag_outlined),
          if (d.list != null) chip('list', d.list!.name, Icons.tag),
        ])
    ]);
  }
}
