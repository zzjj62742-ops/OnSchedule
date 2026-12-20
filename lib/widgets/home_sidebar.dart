import 'dart:io';
import 'mobile_update_notice.dart';
import 'package:flutter/material.dart';
import '../state/app_controller.dart';
import 'package:intl/intl.dart';
import '../models/task_list.dart';
import 'focus_timer.dart';
import 'list_editor.dart';

class HomeSidebar extends StatelessWidget {
  final AppController ctrl;
  final FocusClock clock;
  final bool inDrawer;
  final VoidCallback onNavigate, onCollapse, clearSearch, onSettings, onSync;
  const HomeSidebar(
      {super.key,
      required this.ctrl,
      required this.clock,
      required this.inDrawer,
      required this.onNavigate,
      required this.onCollapse,
      required this.clearSearch,
      required this.onSettings,
      required this.onSync});

  String _formatLastSyncTime(DateTime? lastSyncAt) {
    if (lastSyncAt == null) return '尚未同步';
    final local = lastSyncAt.toLocal();
    final now = DateTime.now();
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return '上次同步 ${DateFormat('HH:mm').format(local)}';
    }
    return '上次同步 ${DateFormat('M/d HH:mm').format(local)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    void closeIfDrawer() {
      if (inDrawer) Navigator.of(context).pop();
    }

    Widget section(String? title, List<Widget> rows, {Widget? action}) {
      return Material(
        color: cs.brightness == Brightness.light
            ? Colors.white
            : cs.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: cs.outlineVariant.withAlpha(130)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(5, 4, 5, 6),
          child: Column(children: [
            if (title != null) ...[
              Padding(
                padding: const EdgeInsets.only(left: 10, right: 2),
                child: SizedBox(
                    height: 38,
                    child: Row(children: [
                      Text(title,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurfaceVariant)),
                      const Spacer(),
                      if (action != null) action,
                    ])),
              ),
              Divider(
                  height: 6,
                  indent: 10,
                  endIndent: 10,
                  color: cs.outlineVariant.withAlpha(130)),
            ],
            ...rows,
          ]),
        ),
      );
    }

    Widget navItem({
      required IconData icon,
      required Color iconColor,
      required String label,
      required int count,
      required bool selected,
      required VoidCallback onTap,
      Widget? trailing,
    }) {
      final quantity = SizedBox(
        width: 24,
        child: count > 0
            ? Text(
                '$count',
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 12,
                  color: selected ? cs.primary : cs.onSurface.withAlpha(140),
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              )
            : null,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 1),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Material(
              color: selected
                  ? Color.alphaBlend(
                      cs.primary.withAlpha(
                          cs.brightness == Brightness.light ? 35 : 50),
                      cs.surface)
                  : Colors.transparent,
              child: Stack(
                children: [
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    selected: selected,
                    selectedTileColor: Colors.transparent,
                    minLeadingWidth: 20,
                    horizontalTitleGap: 10,
                    leading: Icon(icon, size: 20, color: iconColor),
                    title: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    trailing: trailing ?? quantity,
                    onTap: () {
                      onNavigate();
                      onTap();
                      closeIfDrawer();
                    },
                  ),
                  if (selected)
                    Positioned(
                      left: 0,
                      top: 7,
                      bottom: 7,
                      width: 3,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: cs.primary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              )),
        ),
      );
    }

    final editableLists =
        ctrl.lists.where((l) => l.id != TaskList.inboxId).toList();
    return Container(
      width: 245,
      color: cs.brightness == Brightness.light
          ? const Color(0xFFF0F3FA)
          : cs.surfaceContainerLowest,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 14),
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: cs.primary, size: 26),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('如期清单',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      Text('OnSchedule',
                          style: TextStyle(
                              fontSize: 12,
                              letterSpacing: 0.5,
                              color: cs.onSurfaceVariant)),
                    ],
                  ),
                  if (!inDrawer) ...[
                    const Spacer(),
                    IconButton(
                      tooltip: '收起侧边栏',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.menu_open,
                        size: 19,
                        color: cs.onSurface.withAlpha(140),
                      ),
                      onPressed: onCollapse,
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 14),
                children: [
                  section(null, [
                    navItem(
                      icon: Icons.today_outlined,
                      iconColor: ctrl.activeSmartFilter == SmartFilter.today
                          ? cs.primary
                          : cs.onSurface.withAlpha(150),
                      label: '今日任务',
                      count: ctrl.countForSmartFilter(SmartFilter.today),
                      selected: ctrl.activeSmartFilter == SmartFilter.today,
                      onTap: () => ctrl.selectSmartFilter(SmartFilter.today),
                    ),
                    navItem(
                      icon: Icons.inbox_outlined,
                      iconColor: ctrl.activeSmartFilter == SmartFilter.all
                          ? cs.primary
                          : cs.onSurface.withAlpha(150),
                      label: '全部任务',
                      count: ctrl.countForSmartFilter(SmartFilter.all),
                      selected: ctrl.activeSmartFilter == SmartFilter.all,
                      onTap: () => ctrl.selectSmartFilter(SmartFilter.all),
                    ),
                    navItem(
                      icon: Icons.check_circle_outline,
                      iconColor: ctrl.activeSmartFilter == SmartFilter.completed
                          ? cs.primary
                          : cs.onSurface.withAlpha(150),
                      label: '已完成',
                      count: ctrl.countForSmartFilter(SmartFilter.completed),
                      selected: ctrl.activeSmartFilter == SmartFilter.completed,
                      onTap: () =>
                          ctrl.selectSmartFilter(SmartFilter.completed),
                    ),
                    navItem(
                      icon: Icons.delete_outline,
                      iconColor: ctrl.activeSmartFilter == SmartFilter.trash
                          ? cs.primary
                          : cs.onSurface.withAlpha(150),
                      label: '垃圾桶',
                      count: ctrl.countForSmartFilter(SmartFilter.trash),
                      selected: ctrl.activeSmartFilter == SmartFilter.trash,
                      onTap: () => ctrl.selectSmartFilter(SmartFilter.trash),
                    ),
                    Divider(
                      height: 14,
                      thickness: 1,
                      indent: 10,
                      endIndent: 10,
                      color: cs.outlineVariant.withAlpha(160),
                    ),
                    navItem(
                      icon: Icons.calendar_month_outlined,
                      iconColor: ctrl.activeSmartFilter == SmartFilter.calendar
                          ? cs.primary
                          : cs.onSurface.withAlpha(150),
                      label: '视图',
                      count: 0,
                      selected: ctrl.activeSmartFilter == SmartFilter.calendar,
                      onTap: () => ctrl.selectSmartFilter(SmartFilter.calendar),
                    ),
                    ListenableBuilder(
                        listenable: clock,
                        builder: (_, child) => navItem(
                              icon: Icons.timer_outlined,
                              iconColor:
                                  ctrl.activeSmartFilter == SmartFilter.focus
                                      ? cs.primary
                                      : cs.onSurface.withAlpha(150),
                              label: '番茄钟',
                              count: 0,
                              selected:
                                  ctrl.activeSmartFilter == SmartFilter.focus,
                              trailing: clock.deadline == null
                                  ? null
                                  : Text(clock.label,
                                      style: TextStyle(color: cs.primary)),
                              onTap: () {
                                clearSearch();
                                ctrl.setSearchQuery('');
                                clock.suggest(ctrl.selectedTask);
                                ctrl.selectSmartFilter(SmartFilter.focus);
                              },
                            )),
                  ]),
                  const SizedBox(height: 14),
                  section(
                      '我的清单',
                      [
                        ...ctrl.lists
                            .where((l) => l.id == TaskList.inboxId)
                            .map(
                              (list) => navItem(
                                icon: Icons.folder_rounded,
                                iconColor: list.color,
                                label: list.name,
                                count: ctrl.countForList(list.id),
                                selected: ctrl.activeListId == list.id,
                                onTap: () => ctrl.selectList(list.id),
                              ),
                            ),
                        Builder(
                          builder: (context) {
                            final customLists = editableLists;
                            return ReorderableListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              buildDefaultDragHandles: false,
                              itemCount: customLists.length,
                              onReorder: (oldIndex, newIndex) {
                                ctrl.reorderCustomLists(oldIndex, newIndex);
                              },
                              proxyDecorator: (child, index, animation) {
                                return Material(
                                  color: Colors.transparent,
                                  elevation: 3,
                                  borderRadius: BorderRadius.circular(8),
                                  shadowColor: Colors.black26,
                                  child: child,
                                );
                              },
                              itemBuilder: (_, idx) {
                                final list = customLists[idx];
                                final count = ctrl.countForList(list.id);
                                return ReorderableDragStartListener(
                                  key: ValueKey(list.id),
                                  index: idx,
                                  child: navItem(
                                    icon: Icons.folder_rounded,
                                    iconColor: list.color,
                                    label: list.name,
                                    count: count,
                                    selected: ctrl.activeListId == list.id,
                                    onTap: () => ctrl.selectList(list.id),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ],
                      action: Row(mainAxisSize: MainAxisSize.min, children: [
                        SizedBox(
                            width: 40,
                            child: IconButton(
                              tooltip: '新建清单',
                              icon: Icon(Icons.add_circle_outline,
                                  size: 19, color: cs.primary),
                              onPressed: () => showListEditor(context, ctrl),
                            )),
                        if (editableLists.isNotEmpty)
                          SizedBox(
                              width: 40,
                              child: PopupMenuButton<TaskList>(
                                  tooltip: '编辑清单',
                                  position: PopupMenuPosition.under,
                                  icon: Icon(Icons.edit_outlined,
                                      size: 18, color: cs.onSurfaceVariant),
                                  onSelected: (list) => showListEditor(
                                      context, ctrl,
                                      editing: list),
                                  itemBuilder: (_) => [
                                        for (final list in editableLists)
                                          PopupMenuItem(
                                              value: list,
                                              child: Row(children: [
                                                Icon(Icons.folder_rounded,
                                                    size: 20,
                                                    color: list.color),
                                                const SizedBox(width: 10),
                                                Flexible(
                                                    child: Text(list.name,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis))
                                              ]))
                                      ])),
                      ])),
                ],
              ),
            ),
            Divider(height: 1, color: cs.outlineVariant),
            ListenableBuilder(
                listenable: ctrl.syncChanges,
                builder: (context, _) => Material(
                    color: cs.surface,
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 16, right: 6),
                      leading: ctrl.isSyncing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              ctrl.webDavConfig.isConfigured
                                  ? Icons.cloud_done_outlined
                                  : Icons.cloud_off_outlined,
                              size: 18,
                              color: ctrl.webDavConfig.isConfigured
                                  ? Colors.green
                                  : cs.outline,
                            ),
                      title: Text(
                        ctrl.webDavConfig.isConfigured ? '云同步' : '配置云同步',
                        style: const TextStyle(fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: ctrl.webDavConfig.isConfigured
                          ? Text(
                              ctrl.isSyncing
                                  ? '正在同步…'
                                  : (ctrl.lastSyncFailed
                                      ? (ctrl.waitingForNetwork
                                          ? '等待联网，点击重试'
                                          : '同步失败，点击重试')
                                      : _formatLastSyncTime(
                                          ctrl.webDavConfig.lastSyncAt,
                                        )),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: ctrl.lastSyncFailed
                                    ? Colors.redAccent
                                    : cs.onSurface.withAlpha(130),
                              ),
                            )
                          : null,
                      trailing: IconButton(
                        tooltip: '设置与同步',
                        icon: Platform.isAndroid
                            ? const UpdateBadge(
                                child: Icon(Icons.settings_outlined, size: 19))
                            : const Icon(Icons.settings_outlined, size: 19),
                        onPressed: () {
                          closeIfDrawer();
                          onSettings();
                        },
                      ),
                      onTap: () {
                        closeIfDrawer();
                        onSync();
                      },
                    ))),
          ],
        ),
      ),
    );
  }
}
