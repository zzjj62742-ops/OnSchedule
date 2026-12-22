import 'package:flutter/material.dart';
import '../language.dart';
import '../models/task_list.dart';
import '../services/update_service.dart';
import '../state/app_controller.dart';
import 'sync_settings_dialog.dart';
import 'list_editor.dart';

class HomeSidebar extends StatelessWidget {
  final AppController ctrl;
  final bool inDrawer;
  final VoidCallback onNavigate, onCollapse, onSettings, onSearch, onAccount;
  const HomeSidebar(
      {super.key,
      required this.ctrl,
      required this.inDrawer,
      required this.onNavigate,
      required this.onCollapse,
      required this.onSettings,
      required this.onSearch,
      required this.onAccount});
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
    Widget row(
        Widget icon, String title, bool selected, int count, VoidCallback tap,
        {TaskList? list}) {
      void menu(Offset offset) => listMenu(context, ctrl, list!, offset);
      return GestureDetector(
          onLongPressStart: list == null ? null : (d) => menu(d.globalPosition),
          onSecondaryTapDown:
              list == null ? null : (d) => menu(d.globalPosition),
          child: Material(
              color: selected ? cs.primary.withAlpha(26) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => go(tap),
                  child: Row(children: [
                    SizedBox(width: 46, child: Center(child: icon)),
                    Expanded(
                        child: Text(title,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: selected ? cs.primary : cs.onSurface))),
                    last(Text(count == 0 ? '' : '$count',
                        style: TextStyle(
                            fontSize: 13,
                            color:
                                selected ? cs.primary : cs.onSurfaceVariant)))
                  ]))));
    }

    Widget smart(SmartFilter f, String label, IconData icon, Color color) =>
        row(
            Icon(icon, color: color, size: 21),
            label,
            ctrl.activeSmartFilter == f,
            ctrl.countForSmartFilter(f),
            () => ctrl.selectSmartFilter(f));
    final lists = [
      ...ctrl.lists.where((l) => l.id == TaskList.inboxId),
      ...ctrl.lists.where((l) => l.id != TaskList.inboxId)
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
                    child: Column(children: [
                      const SizedBox(height: 14),
                      Row(children: [
                        Expanded(
                            child: InkWell(
                                onTap: () => go(onAccount),
                                child: Row(children: [
                                  last(ProfileIcon(ctrl)),
                                  const SizedBox(width: 4),
                                  Expanded(
                                      child: Text(ctrl.nickname,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 16)))
                                ]))),
                        last(IconButton(
                            tooltip: tr('搜索', 'Search'),
                            icon: const Icon(Icons.search_rounded, size: 21),
                            onPressed: () => go(onSearch))),
                        last(IconButton(
                            tooltip: tr('设置', 'Settings'),
                            icon: const Icon(Icons.settings_outlined, size: 20),
                            onPressed: () => go(onSettings)))
                      ]),
                      ListenableBuilder(
                          listenable: UpdateService.instance,
                          builder: (_, __) {
                            final v = UpdateService.instance.availableVersion;
                            return v == null
                                ? const SizedBox(height: 16)
                                : TextButton(
                                    onPressed: () => go(() => openSyncSettings(
                                        context, ctrl,
                                        page: PrefPage.update)),
                                    child: Text('${tr("新版本", "New")} $v'));
                          }),
                      Expanded(
                          child: ListView(children: [
                        smart(SmartFilter.today, tr('今天', 'Today'),
                            Icons.today_rounded, const Color(0xffed8537)),
                        smart(
                            SmartFilter.completed,
                            tr('已完成', 'Completed'),
                            Icons.check_circle_rounded,
                            const Color(0xff29b58c)),
                        smart(SmartFilter.trash, tr('回收站', 'Trash'),
                            Icons.delete_outline, cs.outline),
                        const Divider(height: 24, indent: 12, endIndent: 12),
                        Row(children: [
                          Expanded(
                              child: InkWell(
                                  onTap: () => go(() =>
                                      ctrl.selectSmartFilter(SmartFilter.all)),
                                  child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Text(tr('收集箱', 'Inbox'),
                                          style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: ctrl.activeSmartFilter ==
                                                      SmartFilter.all
                                                  ? cs.primary
                                                  : cs.onSurfaceVariant))))),
                          last(IconButton(
                              tooltip: tr('新建清单', 'New list'),
                              onPressed: () => showListEditor(context, ctrl),
                              icon: const Icon(Icons.add, size: 21)))
                        ]),
                        for (final l in lists)
                          row(
                              Icon(Icons.circle,
                                  size: 13, color: l.tint(context)),
                              l.displayName,
                              ctrl.activeListId == l.id,
                              ctrl.countForList(l.id),
                              () => ctrl.selectList(l.id),
                              list: l.id == TaskList.inboxId ? null : l)
                      ])),
                      if (!inDrawer)
                        Align(
                            alignment: Alignment.centerLeft,
                            child: IconButton(
                                tooltip: tr('收起侧栏', 'Collapse sidebar'),
                                onPressed: onCollapse,
                                icon: const Icon(Icons.menu_open, size: 20)))
                    ])))));
  }
}
