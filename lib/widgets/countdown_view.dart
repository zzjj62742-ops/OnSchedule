import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../language.dart';
import '../models/countdown_item.dart';
import '../state/app_controller.dart';

class CountdownView extends StatelessWidget {
  final AppController controller;
  final bool wide;

  const CountdownView({
    super.key,
    required this.controller,
    this.wide = false,
  });

  Future<void> _openEditor(BuildContext context, [CountdownItem? existing]) async {
    final saved = await showDialog<CountdownItem>(
      context: context,
      builder: (_) => _CountdownEditDialog(existing: existing),
    );
    if (saved != null) {
      await controller.saveCountdown(saved);
    }
  }

  Future<void> _confirmDelete(BuildContext context, CountdownItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('删除倒数日', 'Delete countdown')),
        content: Text(
          tr('确定删除「${item.title}」吗？', 'Delete "${item.title}"?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr('删除', 'Delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await controller.deleteCountdown(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = controller.countdowns;
        return Scaffold(
          backgroundColor: cs.surfaceContainerLow,
          appBar: AppBar(
            backgroundColor: cs.surfaceContainerLow,
            title: Text(tr('倒数纪念日', 'Countdowns')),
            actions: [
              if (wide)
                IconButton(
                  tooltip: tr('添加倒数日', 'Add countdown'),
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () => _openEditor(context),
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            shape: const CircleBorder(),
            backgroundColor: const Color(0xFF4772FA),
            foregroundColor: Colors.white,
            tooltip: tr('添加倒数日', 'Add countdown'),
            onPressed: () => _openEditor(context),
            child: const Icon(Icons.add, size: 30),
          ),
          body: items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.event_available_outlined,
                          size: 48,
                          color: cs.outline,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr(
                            '还没有倒数纪念日，点右下角 + 添加一个吧',
                            'No countdowns yet. Tap + to add one.',
                          ),
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final delta = item.daysDelta(now);
                    final accent = Color(item.colorValue);
                    final caption = delta > 0
                        ? tr('剩余天数', 'Days left')
                        : delta == 0
                            ? tr('就是今天', 'Today')
                            : tr('已过去', 'Days ago');
                    final displayNumber = delta == 0 ? '0' : '${delta.abs()}';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: cs.outlineVariant.withAlpha(76),
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => _openEditor(context, item),
                        onLongPress: () => _confirmDelete(context, item),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: accent.withAlpha(36),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  item.emoji,
                                  style: const TextStyle(fontSize: 22),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (item.isPinned)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(right: 4),
                                            child: Icon(
                                              Icons.push_pin_rounded,
                                              size: 14,
                                              color: accent,
                                            ),
                                          ),
                                        Flexible(
                                          child: Text(
                                            item.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        item.dateLabel,
                                        if (item.repeatYearly)
                                          tr('每年重复', 'Yearly'),
                                        if (item.notes.isNotEmpty) item.notes,
                                      ].join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: cs.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    displayNumber,
                                    style: TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w700,
                                      color: delta >= 0
                                          ? const Color(0xFF4772FA)
                                          : cs.onSurfaceVariant,
                                      height: 1.05,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    caption,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: delta >= 0
                                              ? const Color(0xFF4772FA)
                                                  .withAlpha(200)
                                              : cs.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _CountdownEditDialog extends StatefulWidget {
  final CountdownItem? existing;

  const _CountdownEditDialog({this.existing});

  @override
  State<_CountdownEditDialog> createState() => _CountdownEditDialogState();
}

class _CountdownEditDialogState extends State<_CountdownEditDialog> {
  static const _uuid = Uuid();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _notesCtrl;
  late DateTime _targetDate;
  late String _emoji;
  late int _colorValue;
  late bool _repeatYearly;
  late bool _isPinned;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    final now = DateTime.now();
    _targetDate = e?.targetDate ?? DateTime(now.year, now.month, now.day + 30);
    _emoji = e?.emoji ?? '🧧';
    _colorValue = e?.colorValue ?? CountdownItem.colorPalette.first;
    _repeatYearly = e?.repeatYearly ?? false;
    _isPinned = e?.isPinned ?? false;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dateText =
        '${_targetDate.year.toString().padLeft(4, '0')}-${_targetDate.month.toString().padLeft(2, '0')}-${_targetDate.day.toString().padLeft(2, '0')}';
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? tr('添加倒数纪念日', 'Add countdown')
            : tr('编辑倒数纪念日', 'Edit countdown'),
      ),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _titleCtrl,
                autofocus: widget.existing == null,
                decoration: InputDecoration(
                  labelText: tr('名称', 'Title'),
                  hintText: tr('如：春节、考试、纪念日', 'e.g., Exam, Anniversary'),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('目标日期', 'Target date')),
                subtitle: Text(dateText),
                trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _targetDate,
                    firstDate: DateTime(1970),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() => _targetDate = picked);
                  }
                },
              ),
              const SizedBox(height: 4),
              Text(
                tr('图标', 'Emoji'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final em in CountdownItem.emojiPresets)
                    ChoiceChip(
                      label: Text(em, style: const TextStyle(fontSize: 16)),
                      selected: _emoji == em,
                      onSelected: (_) => setState(() => _emoji = em),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                tr('颜色', 'Color'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in CountdownItem.colorPalette)
                    InkWell(
                      onTap: () => setState(() => _colorValue = c),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: _colorValue == c
                              ? Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                  width: 2.5,
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('每年重复', 'Repeat yearly')),
                value: _repeatYearly,
                onChanged: (v) => setState(() => _repeatYearly = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('置顶显示', 'Pin to top')),
                value: _isPinned,
                onChanged: (v) => setState(() => _isPinned = v),
              ),
              TextField(
                controller: _notesCtrl,
                decoration: InputDecoration(
                  labelText: tr('备注（可选）', 'Note (optional)'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr('取消', 'Cancel')),
        ),
        FilledButton(
          onPressed: () {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) return;
            final now = DateTime.now().toUtc();
            final item = (widget.existing ??
                    CountdownItem(
                      id: _uuid.v4(),
                      title: title,
                      targetDate: _targetDate,
                      updatedAt: now,
                    ))
                .copyWith(
              title: title,
              targetDate: DateTime(
                _targetDate.year,
                _targetDate.month,
                _targetDate.day,
              ),
              emoji: _emoji,
              colorValue: _colorValue,
              repeatYearly: _repeatYearly,
              isPinned: _isPinned,
              notes: _notesCtrl.text.trim(),
              updatedAt: now,
            );
            Navigator.of(context).pop(item);
          },
          child: Text(tr('保存', 'Save')),
        ),
      ],
    );
  }
}
