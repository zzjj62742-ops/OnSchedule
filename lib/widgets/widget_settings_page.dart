import 'dart:io';

import 'package:flutter/material.dart';

import '../language.dart';
import '../models/countdown_item.dart';
import '../state/app_controller.dart';

class WidgetSettingsPage extends StatelessWidget {
  final AppController controller;

  const WidgetSettingsPage({super.key, required this.controller});

  Future<void> _pinWidget(BuildContext context, String kind) async {
    final ok = await controller.requestPinAndroidWidget(kind);
    if (!context.mounted) return;
    final msg = ok
        ? tr('已请求添加到桌面，请在系统弹窗确认', 'Pin request sent. Confirm on your launcher.')
        : tr(
            '当前桌面不支持一键添加，请在桌面长按 → 小组件 → 如期清单 手动添加',
            'Your launcher does not support auto-pinning. Add it from the launcher widget picker.',
          );
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final items = controller.countdowns;
        final boundId = controller.widgetCountdownId;
        final effectiveBoundId = (boundId != null &&
                items.any((c) => c.id == boundId))
            ? boundId
            : '';
        final previewItem = controller.widgetCountdown;
        final tasks = controller.widgetTasks.take(4).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!Platform.isAndroid)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline,
                        size: 18, color: cs.onSecondaryContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr(
                          '此处配置同步用于 Android 桌面小组件，电脑端可预览效果与绑定事件。',
                          'These settings control Android home-screen widgets. You can preview them here.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: cs.onSecondaryContainer,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            // Countdown widget section
            Text(
              tr('倒数日小组件', 'Countdown widget'),
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            _CountdownWidgetPreview(item: previewItem, now: now),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: effectiveBoundId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: tr('绑定倒数日（按事件 ID 绑定）', 'Bound countdown (by ID)'),
                helperText: tr(
                  '修改日期或名称不会丢失桌面小组件绑定',
                  'Editing the date or title keeps the widget bound.',
                ),
                border: const OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem(
                  value: '',
                  child: Text(
                    tr('自动（跟随首页焦点倒数日）', 'Auto (follow top countdown)'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final c in items)
                  DropdownMenuItem(
                    value: c.id,
                    child: Text(
                      '${c.emoji} ${c.title}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) {
                controller.setWidgetCountdownId(
                  (v == null || v.isEmpty) ? null : v,
                );
              },
            ),
            if (Platform.isAndroid) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: () => _pinWidget(context, 'countdown'),
                icon: const Icon(Icons.add_to_home_screen_outlined, size: 18),
                label: Text(tr('添加倒数日小组件到桌面', 'Pin countdown widget')),
              ),
            ],
            const SizedBox(height: 20),
            // Schedule/tasks widget section
            Text(
              tr('待办清单小组件', 'Tasks widget'),
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            _TasksWidgetPreview(titles: tasks.map((t) => t.title).toList()),
            if (Platform.isAndroid) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => _pinWidget(context, 'schedule'),
                    icon: const Icon(Icons.add_to_home_screen_outlined, size: 18),
                    label: Text(tr('添加待办小组件到桌面', 'Pin tasks widget')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await controller.refreshWidgetsNow();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(tr('已刷新桌面小组件', 'Widgets refreshed')),
                        ),
                      );
                    },
                    icon: const Icon(Icons.refresh, size: 18),
                    label: Text(tr('立即刷新', 'Refresh now')),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _CountdownWidgetPreview extends StatelessWidget {
  final CountdownItem? item;
  final DateTime now;

  const _CountdownWidgetPreview({required this.item, required this.now});

  @override
  Widget build(BuildContext context) {
    final accent = item == null
        ? const Color(0xFF8AB4F8)
        : item!.resolveAccentColor(Brightness.dark, const Color(0xFF8AB4F8));
    final delta = item?.daysDelta(now) ?? 0;
    final status = item == null
        ? tr('暂无倒数日', 'No countdown')
        : delta > 0
            ? tr('还有', 'Left')
            : delta == 0
                ? tr('就是今天', 'Today')
                : tr('已过去', 'Ago');
    final number = item == null
        ? '--'
        : delta == 0
            ? tr('今天', 'Today')
            : '${delta.abs()}';
    final lunar = item?.lunarDisplayLabel(now);
    final dateLine = item == null
        ? tr('点此打开如期清单', 'Tap to open OnSchedule')
        : (lunar != null
            ? '${item!.effectiveDateLabel(now)} · $lunar'
            : item!.effectiveDateLabel(now));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xF21C2643),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item == null ? '如期清单' : '${item!.emoji} ${item!.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  dateLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFB9C9FF),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    number,
                    style: TextStyle(
                      color: accent,
                      fontSize: (item != null && delta == 0) ? 24 : 32,
                      fontWeight: FontWeight.w800,
                      height: 1.0,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (item != null && delta != 0) ...[
                    const SizedBox(width: 2),
                    Text(
                      tr('天', 'd'),
                      style: TextStyle(
                        color: accent.withValues(alpha: 0.85),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                status,
                style: const TextStyle(
                  color: Color(0xFFB9C9FF),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TasksWidgetPreview extends StatelessWidget {
  final List<String> titles;

  const _TasksWidgetPreview({required this.titles});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xF21C2643),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('如期清单   ›', 'OnSchedule   ›'),
            style: const TextStyle(
              color: Color(0xFFB9C9FF),
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          if (titles.isEmpty)
            Text(
              tr('○   暂无待办', '○   No tasks'),
              style: const TextStyle(color: Colors.white, fontSize: 13),
            )
          else
            for (final title in titles)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  '○   ${title.replaceAll('\n', ' ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
        ],
      ),
    );
  }
}
