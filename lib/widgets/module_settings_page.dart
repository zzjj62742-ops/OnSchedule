import 'package:flutter/material.dart';

import '../language.dart';
import '../models/nav_module.dart';
import '../state/app_controller.dart';

class ModuleSettingsPage extends StatelessWidget {
  final AppController controller;

  const ModuleSettingsPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final enabled = List<NavModule>.from(controller.enabledModules);
        final disabled = NavModuleConfig.disabledFor(enabled);

        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                tr(
                  '拖动右侧图标或点击 ↑/↓ 可调整顺序（桌面端左侧导航栏也支持直接拖动排序）；启用超过 5 个时，手机端底部第 5 项会自动收起为「更多」。',
                  'Drag handles or tap ↑/↓ to reorder (desktop sidebar icons can also be dragged directly). On mobile, modules past 5 collapse into "More".',
                ),
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: enabled.length,
                onReorder: (oldIndex, newIndex) {
                  final next = List<NavModule>.from(enabled);
                  if (newIndex > oldIndex) newIndex -= 1;
                  final moved = next.removeAt(oldIndex);
                  next.insert(newIndex, moved);
                  controller.updateEnabledModules(next);
                },
                itemBuilder: (_, index) {
                  final m = enabled[index];
                  return ListTile(
                    key: ValueKey('enabled_${m.name}'),
                    leading: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: m.isRequired
                              ? tr('${m.label}为必选模块', '${m.label} is required')
                              : tr('停用模块', 'Disable module'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            Icons.remove_circle_rounded,
                            color: m.isRequired
                                ? cs.outlineVariant
                                : const Color(0xFFE55353),
                            size: 22,
                          ),
                          onPressed: m.isRequired
                              ? null
                              : () {
                                  final next = List<NavModule>.from(enabled)
                                    ..remove(m);
                                  controller.updateEnabledModules(next);
                                },
                        ),
                        const SizedBox(width: 4),
                        Icon(m.icon, color: cs.onSurfaceVariant, size: 22),
                      ],
                    ),
                    title: Text(m.label),
                    subtitle: Text(
                      m.description,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: tr('上移', 'Move up'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                          onPressed: index == 0
                              ? null
                              : () {
                                  final next = List<NavModule>.from(enabled);
                                  final moved = next.removeAt(index);
                                  next.insert(index - 1, moved);
                                  controller.updateEnabledModules(next);
                                },
                        ),
                        IconButton(
                          tooltip: tr('下移', 'Move down'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          icon:
                              const Icon(Icons.arrow_downward_rounded, size: 18),
                          onPressed: index == enabled.length - 1
                              ? null
                              : () {
                                  final next = List<NavModule>.from(enabled);
                                  final moved = next.removeAt(index);
                                  next.insert(index + 1, moved);
                                  controller.updateEnabledModules(next);
                                },
                        ),
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              Icons.drag_handle_rounded,
                              color: cs.outline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (disabled.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
                child: Text(
                  tr('未启用', 'Disabled'),
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    for (final m in disabled)
                      ListTile(
                        key: ValueKey('disabled_${m.name}'),
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: tr('启用模块', 'Enable module'),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              icon: const Icon(
                                Icons.add_circle_rounded,
                                color: Color(0xFF2E9E6B),
                                size: 22,
                              ),
                              onPressed: () {
                                final next = [...enabled, m];
                                controller.updateEnabledModules(next);
                              },
                            ),
                            const SizedBox(width: 4),
                            Icon(m.icon, color: cs.onSurfaceVariant, size: 22),
                          ],
                        ),
                        title: Text(m.label),
                        subtitle: Text(
                          m.description,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
