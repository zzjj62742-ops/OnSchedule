import 'package:flutter/material.dart';

import '../language.dart';
import '../models/countdown_item.dart';
import '../models/holiday_engine.dart';
import '../state/app_controller.dart';

class CountdownDetailPage extends StatelessWidget {
  final AppController controller;
  final String countdownId;
  final Future<void> Function(CountdownItem item) onEdit;
  final Future<bool> Function(CountdownItem item) onDelete;

  const CountdownDetailPage({
    super.key,
    required this.controller,
    required this.countdownId,
    required this.onEdit,
    required this.onDelete,
  });

  Future<void> _editBuiltInNotes(
    BuildContext context,
    CountdownItem current,
  ) async {
    final ctrl = TextEditingController(text: current.notes);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('${current.title} · 备注', '${current.title} · Notes')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 4,
          minLines: 2,
          decoration: InputDecoration(
            hintText: tr('例如：回家车次、准备礼物', 'e.g. travel plans, gifts'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: Text(tr('保存', 'Save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved != null) {
      await controller.setBuiltInHolidayOverride(current.id, notes: saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        CountdownItem? item;
        for (final c in controller.countdowns) {
          if (c.id == countdownId) {
            item = c;
            break;
          }
        }
        if (item == null) {
          return Scaffold(
            appBar: AppBar(title: Text(tr('倒数详情', 'Countdown detail'))),
            body: Center(
              child: Text(tr('该倒数日已被删除', 'This countdown was deleted')),
            ),
          );
        }

        final current = item;
        final accent = current.resolveAccentColor(cs.brightness, cs.primary);
        final cardBg = current.resolveContainerColor(cs);
        final delta = current.daysDelta(now);
        final isPublicToday =
            delta == 0 && HolidayEngine.isPublicHolidayId(current.id);
        final phaseLabel = isPublicToday
            ? tr('就是今天 · 享受假期吧', 'Today · Enjoy your holiday')
            : delta > 0
                ? tr('还有', 'Left')
                : delta == 0
                    ? tr('就是今天', 'Today')
                    : tr('已过去', 'Elapsed');
        final dayHeadline = delta == 0 ? tr('今天', 'Today') : '${delta.abs()}';
        final unitLabel = delta == 0 ? '' : tr('天', 'days');
        final effectiveDate = current.effectiveTargetDate(now);
        final lunarInfo = CountdownItem.solarToLunar(effectiveDate);
        final dateLine = current.hasTime
            ? '${current.effectiveDateLabel(now)} ${current.timeLabel}'
            : current.effectiveDateLabel(now);

        return Scaffold(
          backgroundColor: cs.surfaceContainerLow,
          appBar: AppBar(
            backgroundColor: cs.surfaceContainerLow,
            title: Text(tr('倒数详情', 'Countdown detail')),
            actions: [
              if (!current.isBuiltIn)
                PopupMenuButton<String>(
                  tooltip: tr('更多操作', 'More'),
                  onSelected: (value) async {
                    if (value == 'delete') {
                      final deleted = await onDelete(current);
                      if (deleted && context.mounted) {
                        Navigator.of(context).pop();
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, color: cs.error, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            tr('删除', 'Delete'),
                            style: TextStyle(color: cs.error),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  current.emoji,
                                  style: const TextStyle(fontSize: 32),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                current.title,
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  phaseLabel,
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    dayHeadline,
                                    style: TextStyle(
                                      fontSize: delta == 0 ? 44 : 58,
                                      height: 1.0,
                                      fontWeight: FontWeight.w800,
                                      color: accent,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  if (unitLabel.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      unitLabel,
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                        color: accent.withValues(alpha: 0.85),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '$dateLine · ${lunarInfo.label}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: cs.onSurfaceVariant),
                              ),
                              if (current.repeatYearly ||
                                  current.isPinned ||
                                  current.tags.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    if (current.isPinned)
                                      _MetaPill(
                                        label: tr('已置顶', 'Pinned'),
                                        color: accent,
                                      ),
                                    if (current.repeatYearly)
                                      _MetaPill(
                                        label: current.isLunar
                                            ? tr('每年农历重复', 'Yearly lunar')
                                            : tr('每年重复', 'Yearly'),
                                        color: accent,
                                      ),
                                    for (final tag in current.tags)
                                      _MetaPill(label: tag, color: accent),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.notes_rounded,
                                    size: 18,
                                    color: cs.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    tr('备注', 'Notes'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SelectableText(
                                current.notes.isNotEmpty
                                    ? current.notes
                                    : tr('暂无备注，点击下方按钮添加',
                                        'No notes yet. Tap below to add.'),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: current.notes.isNotEmpty
                                          ? cs.onSurface
                                          : cs.outline,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                border: Border(
                  top: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
              ),
              child: Center(
                heightFactor: 1.0,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => current.isBuiltIn
                              ? _editBuiltInNotes(context, current)
                              : onEdit(current),
                          icon: Icon(
                            current.isBuiltIn
                                ? Icons.note_alt_outlined
                                : Icons.edit_outlined,
                            size: 18,
                          ),
                          label: Text(
                            current.isBuiltIn
                                ? tr('编辑备注', 'Edit notes')
                                : tr('编辑', 'Edit'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MetaPill extends StatelessWidget {
  final String label;
  final Color color;

  const _MetaPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
