import 'package:flutter/material.dart';
import '../language.dart';
import '../models/task_list.dart';
import '../state/app_controller.dart';
import 'list_editor.dart';
import 'sync_settings_dialog.dart';

class HomeSidebar extends StatelessWidget {
  final AppController ctrl;
  final bool inDrawer;
  final VoidCallback onNavigate, onSettings, onSearch, onAccount;
  const HomeSidebar({
    super.key,
    required this.ctrl,
    required this.inDrawer,
    required this.onNavigate,
    required this.onSettings,
    required this.onSearch,
    required this.onAccount,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    void go(VoidCallback fn) {
      if (inDrawer) Navigator.pop(context);
      onNavigate();
      fn();
    }

    Widget last(Widget child) =>
        SizedBox(width: 46, height: 46, child: Center(child: child));

    Widget sectionHeader(String title, {Widget? trailing}) => Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            if (trailing != null) trailing,
          ],
        );

    Widget row(
      Widget icon,
      String title,
      bool selected,
      int count,
      VoidCallback tap, {
      TaskList? list,
      Color? accentOverride,
    }) {
      void menu(Offset offset) => listMenu(context, ctrl, list!, offset);
      final activeColor = accentOverride ?? cs.primary;
      final textColor = accentOverride ??
          (selected ? cs.primary : cs.onSurface);
      final countColor = accentOverride ??
          (selected ? cs.primary : cs.onSurfaceVariant);
      return GestureDetector(
        onLongPressStart: list == null ? null : (d) => menu(d.globalPosition),
        onSecondaryTapDown: list == null ? null : (d) => menu(d.globalPosition),
        child: Material(
          color: selected
              ? activeColor.withAlpha(accentOverride != null ? 32 : 26)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => go(tap),
            child: Row(
              children: [
                SizedBox(width: 46, child: Center(child: icon)),
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected || accentOverride != null
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: textColor,
                    ),
                  ),
                ),
                last(
                  Text(
                    count == 0 ? '' : '$count',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: accentOverride != null
                          ? FontWeight.w700
                          : FontWeight.w400,
                      color: countColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget smart(
      SmartFilter f,
      String label,
      IconData icon,
      Color color, {
      Color? accentOverride,
    }) =>
        row(
          Icon(icon, color: color, size: 21),
          label,
          ctrl.activeSmartFilter == f,
          ctrl.countForSmartFilter(f),
          () => ctrl.selectSmartFilter(f),
          accentOverride: accentOverride,
        );

    final overdueCount = ctrl.countForSmartFilter(SmartFilter.overdue);
    final hasOverdue = overdueCount > 0;
    final lists = [
      ...ctrl.lists.where((l) => l.id == TaskList.inboxId),
      ...ctrl.lists.where((l) => l.id != TaskList.inboxId),
    ];

    return SizedBox(
      width: inDrawer ? double.infinity : 246,
      child: Material(
        color: cs.brightness == Brightness.dark
            ? cs.surfaceContainerLowest
            : const Color(0xfff5f6fa),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              children: [
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => go(onAccount),
                        child: Row(
                          children: [
                            last(ProfileIcon(ctrl)),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                ctrl.nickname,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    last(
                      IconButton(
                        tooltip: tr('搜索', 'Search'),
                        icon: const Icon(Icons.search_rounded, size: 21),
                        onPressed: () => go(onSearch),
                      ),
                    ),
                    if (inDrawer)
                      last(
                        IconButton(
                          tooltip: tr('设置', 'Settings'),
                          icon: const Icon(Icons.settings_outlined, size: 20),
                          onPressed: () => go(onSettings),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    children: [
                      sectionHeader(tr('任务总览', 'Overview')),
                      smart(
                        SmartFilter.overdue,
                        tr('逾期', 'Overdue'),
                        Icons.history_toggle_off_rounded,
                        hasOverdue ? cs.error : cs.outline,
                        accentOverride: hasOverdue ? cs.error : null,
                      ),
                      smart(
                        SmartFilter.today,
                        tr('今天', 'Today'),
                        Icons.today_rounded,
                        const Color(0xffed8537),
                      ),
                      smart(
                        SmartFilter.all,
                        tr('全部任务', 'All tasks'),
                        Icons.inbox_rounded,
                        cs.primary,
                      ),
                      smart(
                        SmartFilter.completed,
                        tr('已完成', 'Completed'),
                        Icons.check_circle_rounded,
                        const Color(0xff29b58c),
                      ),
                      smart(
                        SmartFilter.trash,
                        tr('回收站', 'Trash'),
                        Icons.delete_outline,
                        cs.outline,
                      ),
                      const Divider(height: 24, indent: 12, endIndent: 12),
                      sectionHeader(
                        tr('我的清单', 'My Lists'),
                        trailing: last(
                          IconButton(
                            tooltip: tr('新建清单', 'New list'),
                            onPressed: () => showListEditor(context, ctrl),
                            icon: const Icon(Icons.add, size: 21),
                          ),
                        ),
                      ),
                      for (final l in lists)
                        row(
                          Icon(Icons.circle, size: 13, color: l.tint(context)),
                          l.displayName,
                          ctrl.activeListId == l.id,
                          ctrl.countForList(l.id),
                          () => ctrl.selectList(l.id),
                          list: l.id == TaskList.inboxId ? null : l,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
