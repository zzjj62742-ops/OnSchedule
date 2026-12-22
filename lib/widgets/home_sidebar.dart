import 'package:onschedule/language.dart';
import 'dart:io';
import 'mobile_update_notice.dart';
import 'package:flutter/material.dart';
import '../state/app_controller.dart';
import 'package:intl/intl.dart';
import '../models/task_list.dart';
import 'focus_timer.dart';
import 'list_editor.dart';

class HomeSidebar extends StatefulWidget {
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

  @override
  State<HomeSidebar> createState() => _HomeSidebarState();
}

class _HomeSidebarState extends State<HomeSidebar> {
  bool editing = false;
  final names = <String, String>{};
  Future<void> toggleEditing() async {
    final controller = ctrl;
    if (editing) {
      for (final list in controller.lists.toList()) {
        final name = names[list.id]?.trim();
        if (name != null && name.isNotEmpty && name != list.name) {
          await controller.updateList(list, name, list.colorValue);
        }
      }
    }
    if (mounted) {
      setState(() {
        editing = !editing;
        names.clear();
        selectedIds.clear();
      });
    }
  }

  final selectedIds = <String>{};
  AppController get ctrl => widget.ctrl;
  FocusClock get clock => widget.clock;
  bool get inDrawer => widget.inDrawer;
  VoidCallback get onNavigate => widget.onNavigate;
  VoidCallback get onCollapse => widget.onCollapse;
  VoidCallback get clearSearch => widget.clearSearch;
  VoidCallback get onSettings => widget.onSettings;
  VoidCallback get onSync => widget.onSync;

  Future<void> removeSelected() async {
    final targets =
        ctrl.lists.where((l) => selectedIds.contains(l.id)).toList();
    if (targets.isEmpty) return;
    String? destination = TaskList.inboxId;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, refresh) => AlertDialog(
                  title: Text(tr('删除清单', 'Delete lists')),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(targets.map((l) => l.name).join('、')),
                    const SizedBox(height: 16),
                    Align(
                        alignment: Alignment.centerLeft,
                        child: Text(tr('清单中的任务', 'Tasks in these lists'),
                            style: Theme.of(ctx).textTheme.bodySmall)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      decoration: InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10))),
                      isExpanded: true,
                      value: destination ?? '',
                      items: [
                        for (final l in ctrl.lists
                            .where((l) => !selectedIds.contains(l.id)))
                          DropdownMenuItem(
                              value: l.id,
                              child: Text(
                                  '${tr('迁移到', 'Move to')} ${l.displayName}',
                                  overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: '',
                            child:
                                Text(tr('任务一并移入垃圾桶', 'Move tasks to Trash'))),
                      ],
                      onChanged: (id) =>
                          refresh(() => destination = id == '' ? null : id),
                    ),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(tr('取消', 'Cancel'))),
                    FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(ctx).colorScheme.error),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(tr('确认删除', 'Delete'))),
                  ],
                )));
    if (confirmed != true || !mounted) return;
    final controller = ctrl;
    for (final list in targets) {
      await controller.deleteList(list.id,
          destination: destination ?? TaskList.inboxId,
          trash: destination == null);
    }
    if (mounted) {
      setState(() {
        selectedIds.clear();
        editing = false;
      });
    }
  }

  String _formatLastSyncTime(DateTime? lastSyncAt) {
    if (lastSyncAt == null) return tr('尚未同步', 'Never synced');
    final local = lastSyncAt.toLocal();
    final now = DateTime.now();
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return tr('上次同步 ${DateFormat('HH:mm').format(local)}',
          'Synced ${DateFormat('HH:mm').format(local)}');
    }
    return tr('上次同步 ${DateFormat('M/d HH:mm').format(local)}',
        'Synced ${DateFormat('M/d HH:mm').format(local)}');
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
                textAlign: TextAlign.center,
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
                  Expanded(
                      child: FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('如期清单', 'OnSchedule'),
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold)),
                              Text(tr('OnSchedule', '如期清单'),
                                  style: TextStyle(
                                      fontSize: 12,
                                      letterSpacing: 0.5,
                                      color: cs.onSurfaceVariant)),
                            ],
                          ))),
                  if (!inDrawer) ...[
                    IconButton(
                      tooltip: tr('收起侧边栏', 'Hide sidebar'),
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
                      label: tr('今日任务', 'Today'),
                      count: ctrl.countForSmartFilter(SmartFilter.today),
                      selected: ctrl.activeSmartFilter == SmartFilter.today,
                      onTap: () => ctrl.selectSmartFilter(SmartFilter.today),
                    ),
                    navItem(
                      icon: Icons.inbox_outlined,
                      iconColor: ctrl.activeSmartFilter == SmartFilter.all
                          ? cs.primary
                          : cs.onSurface.withAlpha(150),
                      label: tr('全部任务', 'All tasks'),
                      count: ctrl.countForSmartFilter(SmartFilter.all),
                      selected: ctrl.activeSmartFilter == SmartFilter.all,
                      onTap: () => ctrl.selectSmartFilter(SmartFilter.all),
                    ),
                    navItem(
                      icon: Icons.check_circle_outline,
                      iconColor: ctrl.activeSmartFilter == SmartFilter.completed
                          ? cs.primary
                          : cs.onSurface.withAlpha(150),
                      label: tr('已完成', 'Completed'),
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
                      label: tr('垃圾桶', 'Trash'),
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
                      label: tr('视图', 'Calendar'),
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
                              label: tr('番茄钟', 'Focus'),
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
                      tr('我的清单', 'My lists'),
                      [
                        ...ctrl.lists
                            .where((l) => l.id == TaskList.inboxId)
                            .map(
                              (list) => navItem(
                                icon: Icons.folder_rounded,
                                iconColor: list.color,
                                label: list.displayName,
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
                                if (editing) {
                                  final chosen = selectedIds.contains(list.id);
                                  return Container(
                                      key: ValueKey(list.id),
                                      margin: const EdgeInsets.symmetric(
                                          vertical: 3, horizontal: 4),
                                      padding: const EdgeInsets.only(left: 9),
                                      decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          color: chosen
                                              ? cs.errorContainer.withAlpha(80)
                                              : cs.surfaceContainerHighest
                                                  .withAlpha(95)),
                                      child: Row(children: [
                                        Icon(Icons.folder_rounded,
                                            color: list.color, size: 19),
                                        const SizedBox(width: 8),
                                        Expanded(
                                            child: TextFormField(
                                          initialValue:
                                              names[list.id] ?? list.name,
                                          style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w500,
                                              color: cs.onSurface),
                                          decoration: InputDecoration(
                                              isDense: true,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 9),
                                              border: InputBorder.none,
                                              focusedBorder:
                                                  UnderlineInputBorder(
                                                      borderSide: BorderSide(
                                                          color: cs.primary))),
                                          onChanged: (name) =>
                                              names[list.id] = name,
                                          onFieldSubmitted: (name) {
                                            if (name.trim().isNotEmpty) {
                                              ctrl.updateList(list, name.trim(),
                                                  list.colorValue);
                                            }
                                          },
                                        )),
                                        Checkbox(
                                            value: chosen,
                                            activeColor: cs.error,
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(5)),
                                            onChanged: (checked) =>
                                                setState(() {
                                                  if (checked == true) {
                                                    selectedIds.add(list.id);
                                                  } else {
                                                    selectedIds.remove(list.id);
                                                  }
                                                })),
                                      ]));
                                }
                                return ReorderableDragStartListener(
                                  key: ValueKey(list.id),
                                  index: idx,
                                  child: navItem(
                                    icon: Icons.folder_rounded,
                                    iconColor: list.color,
                                    label: list.displayName,
                                    count: count,
                                    selected: ctrl.activeListId == list.id,
                                    onTap: () => ctrl.selectList(list.id),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                        if (editing && selectedIds.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
                              child: SizedBox(
                                  width: double.infinity,
                                  child: TextButton.icon(
                                      style: TextButton.styleFrom(
                                          foregroundColor: cs.error,
                                          backgroundColor:
                                              cs.errorContainer.withAlpha(80),
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10))),
                                      onPressed: removeSelected,
                                      icon: const Icon(Icons.delete_outline,
                                          size: 18),
                                      label: Text(
                                          '${tr('删除所选清单', 'Delete lists')} (${selectedIds.length})')))),
                      ],
                      action: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (editableLists.isNotEmpty)
                          SizedBox(
                              width: 36,
                              child: IconButton(
                                  tooltip: tr('编辑清单', 'Edit lists'),
                                  color: editing
                                      ? cs.primary
                                      : cs.onSurfaceVariant,
                                  icon: Icon(
                                      editing
                                          ? Icons.check
                                          : Icons.edit_outlined,
                                      size: 18),
                                  onPressed: toggleEditing)),
                        if (!editing)
                          SizedBox(
                              width: 40,
                              child: IconButton(
                                  tooltip: tr('新建清单', 'New list'),
                                  icon: Icon(Icons.add_circle_outline,
                                      size: 19, color: cs.primary),
                                  onPressed: () =>
                                      showListEditor(context, ctrl))),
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
                        ctrl.webDavConfig.isConfigured
                            ? tr('云同步', 'Sync')
                            : tr('配置云同步', 'Set up sync'),
                        style: const TextStyle(fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: ctrl.webDavConfig.isConfigured
                          ? Text(
                              ctrl.isSyncing
                                  ? tr('正在同步…', 'Syncing…')
                                  : (ctrl.lastSyncFailed
                                      ? (ctrl.waitingForNetwork
                                          ? tr('等待联网，点击重试', 'Offline. Retry')
                                          : tr('同步失败，点击重试',
                                              'Sync failed. Retry'))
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
                        tooltip: tr('设置与同步', 'Settings & sync'),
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
