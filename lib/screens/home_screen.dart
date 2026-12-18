import 'dart:io';
import '../services/update_service.dart';
import '../widgets/update_panel.dart';
import '../widgets/focus_timer.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:confetti/confetti.dart';
import '../models/planning.dart';
import '../widgets/task_motion.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/task_item.dart';
import '../models/task_list.dart';
import '../services/desktop_service.dart';
import '../services/reminder_service.dart';
import '../state/app_controller.dart';
import '../widgets/add_task_dialog.dart';
import '../widgets/calendar_view.dart';
import '../widgets/sync_settings_dialog.dart';
import '../widgets/task_detail_panel.dart';
import '../widgets/task_tile.dart';

class HomeScreen extends StatefulWidget {
  final AppController controller;

  const HomeScreen({super.key, required this.controller});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  String? _announced;
  void _updateReady() {
    final updates = UpdateService.instance;
    final next = updates.ready?.version;
    if (!mounted ||
        updates.busy ||
        next == null ||
        next == _announced ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _announced = next;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 10),
        content: Text('如期清单 $next 已下载'),
        action: SnackBarAction(
            label: '查看更新',
            onPressed: () => confirmUpdate(context, widget.controller))));
  }

  final _clock = FocusClock();
  final _quickAddCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  bool _showSearch = false;
  bool _sidebarCollapsed = false;
  bool _isMultiSelectMode = false;
  final Set<String> _batchSelectedIds = {};

  final _confetti =
      ConfettiController(duration: const Duration(milliseconds: 220));
  final _shortcut = HotKey(
      key: PhysicalKeyboardKey.keyQ,
      modifiers: [HotKeyModifier.alt],
      scope: HotKeyScope.system);
  bool _adding = false;

  Future<void> _register() async {
    try {
      await hotKeyManager.register(_shortcut, keyDownHandler: (_) async {
        if (!mounted || _adding || widget.controller.isLoading) return;
        _adding = true;
        try {
          await DesktopService.instance.showWindow();
          if (mounted && ModalRoute.of(context)?.isCurrent == true) {
            await showDialog<void>(
                context: context,
                builder: (_) => AddTaskDialog(controller: widget.controller));
          }
        } finally {
          _adding = false;
        }
      });
    } catch (e) {
      debugPrint('Alt+Q: $e');
    }
  }

  void _completed(bool finish, Future<bool> Function() undo) {
    if (!mounted) return;
    if (Platform.isAndroid) HapticFeedback.lightImpact();
    if (finish && !MediaQuery.disableAnimationsOf(context)) _confetti.play();
    final messenger = ScaffoldMessenger.of(context);
    messenger.removeCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 3),
        content: Text(finish ? '今天的任务全部完成！' : '任务已完成'),
        action: SnackBarAction(
            label: '撤销',
            onPressed: () async {
              if (!await undo() && mounted) {
                messenger.showSnackBar(
                    const SnackBar(content: Text('任务已变动，无法自动撤销')));
              }
            })));
  }

  static const _listPalette = [
    0xFF4772FA,
    0xFFFF8F00,
    0xFF26A69A,
    0xFFE53935,
    0xFF8E24AA,
    0xFF43A047,
    0xFF546E7A,
  ];

  @override
  void initState() {
    super.initState();
    UpdateService.instance.addListener(_updateReady);
    _clock.loadDurations();
    _clock.onEnd = () => announceFocus(context, _clock);
    widget.controller.completionNotice = _completed;
    if (Platform.isWindows) _register();
    WidgetsBinding.instance.addObserver(this);
    DesktopService.instance.initTray(
      onSync: _triggerSync,
      onWindowShown: () => widget.controller.syncIfDue(),
    );
    ReminderService.instance.startForegroundWatcher(
      getTasks: () => widget.controller.allTasks,
      onReminderTriggered: (tasks) {
        if (!mounted) return;
        if (tasks.length > 1) {
          showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                      title: Text('任务提醒 · ${tasks.length}'),
                      content: SizedBox(
                          width: 360,
                          child: SingleChildScrollView(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                for (final t in tasks)
                                  Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 6),
                                      child: Text('•  ${t.title}'))
                              ]))),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('知道了'))
                      ]));
          return;
        }
        final task = tasks.single;
        showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.notifications_active, color: Color(0xFF4772FA)),
                SizedBox(width: 8),
                Text('任务提醒'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (task.notes.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(task.notes),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('知道了'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.controller.toggleTaskCompleted(task);
                },
                child: const Text('标记完成'),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _clock.tick(DateTime.now());
      widget.controller.refreshDay();
      UpdateService.instance.poll();
      widget.controller.syncIfDue();
    }
  }

  @override
  void dispose() {
    widget.controller.completionNotice = null;
    UpdateService.instance.removeListener(_updateReady);
    _clock.dispose();
    _confetti.dispose();
    if (Platform.isWindows) hotKeyManager.unregister(_shortcut);
    WidgetsBinding.instance.removeObserver(this);
    _quickAddCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showListDialog({TaskList? editing}) async {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    var selectedColor = editing?.colorValue ?? _listPalette.first;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(editing == null ? '新建清单' : '编辑清单'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: '例如：学习、购物、项目资料',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: _listPalette.map((colorVal) {
                  final active = colorVal == selectedColor;
                  return GestureDetector(
                    onTap: () => setDlgState(() => selectedColor = colorVal),
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: Color(colorVal),
                      child: active
                          ? const Icon(Icons.check,
                              size: 16, color: Colors.white)
                          : null,
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            if (editing != null && editing.id != TaskList.inboxId)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (c) => AlertDialog(
                      title: const Text('删除清单'),
                      content: Text(
                        '确定删除清单「${editing.name}」吗？（该清单下的任务会自动移回「收集箱」，不会丢失）',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(c).pop(false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.redAccent,
                          ),
                          onPressed: () => Navigator.of(c).pop(true),
                          child: const Text('确认删除'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await widget.controller.deleteList(editing.id);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  }
                },
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('删除清单'),
              ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                if (editing == null) {
                  await widget.controller.addList(nameCtrl.text, selectedColor);
                } else {
                  await widget.controller
                      .updateList(editing, nameCtrl.text, selectedColor);
                }
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: Text(editing == null ? '创建' : '保存'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
  }

  void _toggleMultiSelectMode() {
    setState(() {
      _isMultiSelectMode = !_isMultiSelectMode;
      _batchSelectedIds.clear();
    });
  }

  Future<void> _deleteSelectedBatch() async {
    if (_batchSelectedIds.isEmpty) return;
    final targets = widget.controller.visibleTasks
        .where((t) => _batchSelectedIds.contains(t.id))
        .toList();
    if (targets.isEmpty) return;

    final inTrash = widget.controller.activeSmartFilter == SmartFilter.trash;
    await widget.controller.deleteTasksBatch(targets);
    setState(() {
      _batchSelectedIds.clear();
      _isMultiSelectMode = false;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            inTrash
                ? '已彻底删除 ${targets.length} 条任务'
                : '已将 ${targets.length} 条任务移入垃圾桶',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _restoreSelectedBatch() async {
    if (_batchSelectedIds.isEmpty) return;
    final targets = widget.controller.visibleTasks
        .where((t) => _batchSelectedIds.contains(t.id))
        .toList();
    if (targets.isEmpty) return;

    await widget.controller.restoreTasksBatch(targets);
    setState(() {
      _batchSelectedIds.clear();
      _isMultiSelectMode = false;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已从垃圾桶恢复 ${targets.length} 条任务'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openSyncSettings() async {
    await showDialog<void>(
      context: context,
      builder: (_) => SyncSettingsDialog(controller: widget.controller),
    );
  }

  Future<void> _triggerSync() async {
    if (!widget.controller.webDavConfig.isConfigured) {
      await _openSyncSettings();
      return;
    }
    final res = await widget.controller.syncNow();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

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

  Future<void> _showTaskContextMenu(
    TaskItem task,
    Offset globalPosition,
  ) async {
    final ctrl = widget.controller;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = RelativeRect.fromRect(
      Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 0, 0),
      Offset.zero & overlay.size,
    );

    if (task.isTrashed) {
      final action = await showMenu<String>(
        context: context,
        position: position,
        items: const [
          PopupMenuItem(
            value: 'restore',
            child: Row(
              children: [
                Icon(Icons.restore_from_trash, size: 18, color: Colors.green),
                SizedBox(width: 10),
                Text('从垃圾桶恢复'),
              ],
            ),
          ),
          PopupMenuItem(
            value: 'delete',
            child: Row(
              children: [
                Icon(Icons.delete_forever_outlined,
                    size: 18, color: Colors.redAccent),
                SizedBox(width: 10),
                Text('彻底删除', style: TextStyle(color: Colors.redAccent)),
              ],
            ),
          ),
        ],
      );
      if (action == 'restore') {
        await ctrl.restoreTasksBatch([task]);
      } else if (action == 'delete') {
        await ctrl.deleteTask(task);
      }
      return;
    }

    final cs = Theme.of(context).colorScheme;
    final action = await showMenu<String>(
      context: context,
      position: position,
      items: [
        PopupMenuItem(
          value: 'pin',
          child: Row(
            children: [
              Icon(
                task.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                size: 18,
                color: task.isPinned ? cs.primary : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Text(task.isPinned ? '取消置顶' : '置顶任务'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'toggle',
          child: Row(
            children: [
              Icon(
                task.isCompleted
                    ? Icons.radio_button_unchecked
                    : Icons.check_box_outlined,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Text(task.isCompleted ? '标记为未完成' : '标记为已完成'),
            ],
          ),
        ),
        const PopupMenuDivider(height: 8),
        PopupMenuItem<String>(
          enabled: false,
          height: 40,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: TaskPriority.values.map((p) {
              final selected = task.priority == p;
              return InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => Navigator.of(context).pop('prio_${p.name}'),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? p.color.withAlpha(30) : null,
                    borderRadius: BorderRadius.circular(6),
                    border: selected
                        ? Border.all(color: p.color.withAlpha(140))
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.flag, size: 15, color: p.color),
                      const SizedBox(width: 2),
                      Text(
                        p.label,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        PopupMenuItem(
          value: 'move',
          child: Row(
            children: [
              Icon(
                Icons.drive_file_move_outlined,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              const Text('移动到文件夹…'),
            ],
          ),
        ),
        const PopupMenuDivider(height: 8),
        const PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
              SizedBox(width: 10),
              Text('移入垃圾桶', style: TextStyle(color: Colors.redAccent)),
            ],
          ),
        ),
      ],
    );

    if (action == null || !mounted) return;
    if (action == 'pin') {
      await ctrl.toggleTaskPinned(task);
    } else if (action == 'toggle') {
      await ctrl.toggleTaskCompleted(task);
    } else if (action.startsWith('prio_')) {
      final name = action.substring(5);
      final prio = TaskPriority.values.firstWhere(
        (p) => p.name == name,
        orElse: () => TaskPriority.none,
      );
      await ctrl.updateTask(task.copyWith(priority: prio));
    } else if (action == 'move') {
      final targetListId = await showMenu<String>(
        context: context,
        position: position,
        items: ctrl.lists
            .map(
              (l) => PopupMenuItem<String>(
                value: l.id,
                child: Row(
                  children: [
                    Icon(Icons.folder_rounded, size: 17, color: l.color),
                    const SizedBox(width: 10),
                    Expanded(child: Text(l.name)),
                    if (task.listId == l.id)
                      Icon(Icons.check, size: 16, color: cs.primary),
                  ],
                ),
              ),
            )
            .toList(),
      );
      if (targetListId != null && targetListId != task.listId) {
        await ctrl.updateTask(task.copyWith(listId: targetListId));
      }
    } else if (action == 'delete') {
      await ctrl.deleteTask(task);
    }
  }

  Widget _buildSidebar({bool inDrawer = false}) {
    final ctrl = widget.controller;
    final cs = Theme.of(context).colorScheme;

    void closeIfDrawer() {
      if (inDrawer) Navigator.of(context).pop();
    }

    Widget section(String title, List<Widget> rows, {Widget? action}) {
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
                    trailing: trailing ??
                        SizedBox(
                          width: 24,
                          child: count > 0
                              ? Text(
                                  '$count',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: selected
                                        ? cs.primary
                                        : cs.onSurface.withAlpha(140),
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                )
                              : null,
                        ),
                    onTap: () {
                      if (_isMultiSelectMode) {
                        setState(() {
                          _isMultiSelectMode = false;
                          _batchSelectedIds.clear();
                        });
                      }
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
                      onPressed: () => setState(() => _sidebarCollapsed = true),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 14),
                children: [
                  section('智能清单', [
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
                      label: '月历',
                      count: 0,
                      selected: ctrl.activeSmartFilter == SmartFilter.calendar,
                      onTap: () => ctrl.selectSmartFilter(SmartFilter.calendar),
                    ),
                    ListenableBuilder(
                        listenable: _clock,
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
                              trailing: _clock.deadline == null
                                  ? null
                                  : Text(_clock.label,
                                      style: TextStyle(color: cs.primary)),
                              onTap: () {
                                _showSearch = false;
                                _searchCtrl.clear();
                                ctrl.setSearchQuery('');
                                _clock.suggest(ctrl.selectedTask);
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
                            final customLists = ctrl.lists
                                .where((l) => l.id != TaskList.inboxId)
                                .toList();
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
                                  child: _HoverableSidebarListItem(
                                    builder: (hovered) => navItem(
                                      icon: Icons.folder_rounded,
                                      iconColor: list.color,
                                      label: list.name,
                                      count: count,
                                      selected: ctrl.activeListId == list.id,
                                      onTap: () => ctrl.selectList(list.id),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          AnimatedOpacity(
                                            opacity: (!(Platform.isWindows ||
                                                        Platform.isMacOS ||
                                                        Platform.isLinux) ||
                                                    hovered)
                                                ? 1.0
                                                : 0.0,
                                            duration: const Duration(
                                                milliseconds: 140),
                                            child: IgnorePointer(
                                              ignoring: (Platform.isWindows ||
                                                      Platform.isMacOS ||
                                                      Platform.isLinux) &&
                                                  !hovered,
                                              child: IconButton(
                                                tooltip: '编辑清单',
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 28,
                                                  minHeight: 28,
                                                ),
                                                icon: Icon(
                                                  Icons.edit_outlined,
                                                  size: 15,
                                                  color: cs.onSurface
                                                      .withAlpha(140),
                                                ),
                                                onPressed: () =>
                                                    _showListDialog(
                                                        editing: list),
                                              ),
                                            ),
                                          ),
                                          SizedBox(
                                            width: 24,
                                            child: count > 0
                                                ? Text(
                                                    '$count',
                                                    textAlign: TextAlign.right,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color:
                                                          ctrl.activeListId ==
                                                                  list.id
                                                              ? cs.primary
                                                              : cs.onSurface
                                                                  .withAlpha(
                                                                      140),
                                                      fontWeight:
                                                          ctrl.activeListId ==
                                                                  list.id
                                                              ? FontWeight.w600
                                                              : FontWeight.w400,
                                                    ),
                                                  )
                                                : null,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ],
                      action: IconButton(
                        tooltip: '新建清单',
                        icon: Icon(Icons.add_circle_outline,
                            size: 19, color: cs.primary),
                        onPressed: () => _showListDialog(),
                      )),
                ],
              ),
            ),
            Divider(height: 1, color: cs.outlineVariant),
            Material(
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
                    tooltip: '同步与桌面设置',
                    icon: const Icon(Icons.settings_outlined, size: 19),
                    onPressed: () {
                      closeIfDrawer();
                      _openSyncSettings();
                    },
                  ),
                  onTap: () {
                    closeIfDrawer();
                    _triggerSync();
                  },
                )),
          ],
        ),
      ),
    );
  }

  Widget _sortButton() {
    final ctrl = widget.controller;
    return PopupMenuButton<TaskSort>(
      tooltip: '排序',
      icon: const Icon(Icons.sort, size: 22),
      onSelected: ctrl.setTaskSort,
      itemBuilder: (_) => [
        for (final mode in TaskSort.values)
          CheckedPopupMenuItem(
              value: mode,
              checked: ctrl.taskSort == mode,
              child: Text(mode.label)),
      ],
    );
  }

  Widget _buildTaskListPane({required bool isWide}) {
    final ctrl = widget.controller;
    final tasks = ctrl.visibleTasks;
    final cs = Theme.of(context).colorScheme;

    void openTaskEditor(String taskId) {
      ctrl.selectTask(taskId);
      if (!isWide) {
        final target = ctrl.allTasks.firstWhere((t) => t.id == taskId);
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AnimatedBuilder(
              animation: ctrl,
              builder: (_, __) {
                final latest = ctrl.allTasks.firstWhere(
                  (t) => t.id == taskId,
                  orElse: () => target,
                );
                return TaskDetailPanel(
                  controller: ctrl,
                  task: latest,
                  isFullScreen: true,
                );
              },
            ),
          ),
        );
      }
    }

    final inTrash = ctrl.activeSmartFilter == SmartFilter.trash;
    final inCalendar = ctrl.activeSmartFilter == SmartFilter.calendar &&
        ctrl.searchQuery.trim().isEmpty;

    final listContent = Column(
      children: [
        if (isWide)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
            child: Row(
              children: [
                if (_sidebarCollapsed) ...[
                  IconButton(
                    tooltip: '展开侧边栏',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.menu, size: 20),
                    onPressed: () => setState(() => _sidebarCollapsed = false),
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    ctrl.currentSectionTitle,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (ctrl.activeSmartFilter == SmartFilter.completed &&
                    tasks.isNotEmpty)
                  TextButton.icon(
                    onPressed: () async {
                      final n = await ctrl.clearCompletedTasks();
                      if (mounted && n > 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('已将 $n 条已完成任务移入垃圾桶')),
                        );
                      }
                    },
                    icon: const Icon(
                      Icons.delete_sweep,
                      size: 18,
                      color: Colors.redAccent,
                    ),
                    label: const Text(
                      '一键清空',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  ),
                if (!inCalendar)
                  IconButton(
                    tooltip: _isMultiSelectMode ? '完成编辑' : '批量编辑',
                    icon: Icon(
                      _isMultiSelectMode ? Icons.check : Icons.edit_outlined,
                      size: 20,
                      color: _isMultiSelectMode ? cs.primary : null,
                    ),
                    onPressed: _toggleMultiSelectMode,
                  ),
                if (ctrl.activeSmartFilter != SmartFilter.calendar ||
                    ctrl.searchQuery.trim().isNotEmpty)
                  _sortButton(),
                IconButton(
                  tooltip: '搜索任务',
                  icon: const Icon(Icons.search, size: 20),
                  onPressed: () => setState(() => _showSearch = !_showSearch),
                ),
              ],
            ),
          ),
        if (_showSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _searchCtrl,
              autofocus: true,
              decoration: InputDecoration(
                hintText: '搜索任务标题或备注…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _searchCtrl.clear();
                    ctrl.setSearchQuery('');
                    setState(() => _showSearch = false);
                  },
                ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onChanged: ctrl.setSearchQuery,
            ),
          ),
        if (inCalendar)
          Expanded(
            child: CalendarView(
              controller: ctrl,
              isWide: isWide,
              onOpenTask: openTaskEditor,
            ),
          )
        else ...[
          if (_isMultiSelectMode)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: cs.primaryContainer.withAlpha(140),
              child: Row(
                children: [
                  Text(
                    '已选 ${_batchSelectedIds.length} 项',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        if (_batchSelectedIds.length == tasks.length) {
                          _batchSelectedIds.clear();
                        } else {
                          _batchSelectedIds
                            ..clear()
                            ..addAll(tasks.map((t) => t.id));
                        }
                      });
                    },
                    child: Text(
                      _batchSelectedIds.length == tasks.length &&
                              tasks.isNotEmpty
                          ? '取消全选'
                          : '全选',
                    ),
                  ),
                  if (inTrash) ...[
                    const SizedBox(width: 4),
                    OutlinedButton.icon(
                      onPressed: _batchSelectedIds.isEmpty
                          ? null
                          : _restoreSelectedBatch,
                      icon: const Icon(Icons.restore_from_trash, size: 18),
                      label: const Text('恢复'),
                    ),
                  ],
                  const SizedBox(width: 4),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                    ),
                    onPressed:
                        _batchSelectedIds.isEmpty ? null : _deleteSelectedBatch,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: Text(inTrash ? '彻底删除' : '一键删除'),
                  ),
                ],
              ),
            ),

          // Quick inline add bar (or Trash notice bar)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: Row(
              children: [
                if (inTrash) ...[
                  Expanded(
                    child: Text(
                      '垃圾桶中的任务在这里删除后才会彻底清除',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withAlpha(150),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (tasks.isNotEmpty)
                    TextButton.icon(
                      onPressed: () async {
                        final n = await ctrl.emptyTrash();
                        if (mounted && n > 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('已彻底清空垃圾桶（$n 条任务）')),
                          );
                        }
                      },
                      icon: const Icon(
                        Icons.delete_forever,
                        size: 18,
                        color: Colors.redAccent,
                      ),
                      label: const Text(
                        '清空垃圾桶',
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                ] else ...[
                  Expanded(
                    child: TextField(
                      controller: _quickAddCtrl,
                      decoration: InputDecoration(
                        hintText: '添加任务，如明天下午3点开组会',
                        isDense: true,
                        filled: true,
                        fillColor: cs.surfaceContainerHighest.withAlpha(65),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        suffixIcon: Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: IconButton(
                            tooltip: '详细新建任务 (Ctrl+N)',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.add_circle_outline,
                              size: 20,
                              color: cs.onSurface.withAlpha(130),
                            ),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => AddTaskDialog(controller: ctrl),
                            ),
                          ),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(
                            color: cs.primary,
                            width: 1.4,
                          ),
                        ),
                      ),
                      onSubmitted: (val) async {
                        if (val.trim().isEmpty) return;
                        DateTime? due;
                        if (ctrl.activeSmartFilter == SmartFilter.today) {
                          final now = DateTime.now();
                          due = DateTime(now.year, now.month, now.day, 18, 0);
                        }
                        final parsed = parseTask(val, DateTime.now());
                        await ctrl.createTask(
                            title: parsed.title,
                            dueDate: parsed.due ?? due,
                            reminderAt: parsed.reminder);
                        if (!mounted) return;
                        _quickAddCtrl.clear();
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),

          Expanded(
            child: tasks.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.task_alt_rounded,
                          size: 56,
                          color: cs.outline.withAlpha(120),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '这里还没有任务',
                          style: TextStyle(color: cs.onSurface.withAlpha(140)),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 80),
                    itemCount: tasks.length,
                    itemBuilder: (_, index) {
                      final task = tasks[index];
                      final subtasks = ctrl.subtasksForTask(task.id);
                      final attachments = ctrl.attachmentsForTask(task.id);
                      return TaskMotion(
                          key: ValueKey(task.id),
                          entering: ctrl.isNew(task.id),
                          leaving:
                              ctrl.hideCompleted && ctrl.isCompleting(task.id),
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: GestureDetector(
                                  onLongPressStart: Platform.isAndroid
                                      ? (d) => _showTaskContextMenu(
                                          task, d.globalPosition)
                                      : null,
                                  child: TaskTile(
                                    isCompleting: ctrl.isCompleting(task.id),
                                    task: task,
                                    list: ctrl.getListById(task.listId),
                                    subtaskCount: subtasks.length,
                                    completedSubtaskCount: subtasks
                                        .where((s) => s.isCompleted)
                                        .length,
                                    attachmentCount: attachments.length,
                                    isSelected: isWide &&
                                        ctrl.selectedTaskId == task.id,
                                    isMultiSelectMode: _isMultiSelectMode,
                                    isCheckedForBatch:
                                        _batchSelectedIds.contains(task.id),
                                    onToggle: () =>
                                        ctrl.toggleTaskCompleted(task),
                                    onSecondaryTapDown: (Platform.isWindows ||
                                            Platform.isMacOS ||
                                            Platform.isLinux)
                                        ? (d) => _showTaskContextMenu(
                                              task,
                                              d.globalPosition,
                                            )
                                        : null,
                                    onTap: () {
                                      if (_isMultiSelectMode) {
                                        setState(() {
                                          if (_batchSelectedIds
                                              .contains(task.id)) {
                                            _batchSelectedIds.remove(task.id);
                                          } else {
                                            _batchSelectedIds.add(task.id);
                                          }
                                        });
                                        return;
                                      }
                                      openTaskEditor(task.id);
                                    },
                                  ))));
                    },
                  ),
          ),
        ],
      ],
    );

    if (inCalendar) return listContent;
    return Container(
      color: Theme.of(context).cardColor,
      child: listContent,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        if (ctrl.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final width = MediaQuery.of(context).size.width;
        final isWide = width >= 900;
        final selectedTask = ctrl.selectedTask;
        final isDesktop =
            Platform.isWindows || Platform.isMacOS || Platform.isLinux;

        final focus = ctrl.activeSmartFilter == SmartFilter.focus;
        final page = FocusPage(
            clock: _clock,
            controller: ctrl,
            wide: isWide,
            expandSidebar: _sidebarCollapsed
                ? () => setState(() => _sidebarCollapsed = false)
                : null);
        final base = Scaffold(
          drawer: isWide ? null : Drawer(child: _buildSidebar(inDrawer: true)),
          appBar: isWide
              ? null
              : AppBar(
                  title: Text(ctrl.currentSectionTitle),
                  actions: focus
                      ? null
                      : [
                          if (ctrl.activeSmartFilter == SmartFilter.completed &&
                              ctrl.visibleTasks.isNotEmpty)
                            TextButton.icon(
                              onPressed: () async {
                                final n = await ctrl.clearCompletedTasks();
                                if (mounted && n > 0) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text('已将 $n 条已完成任务移入垃圾桶')),
                                  );
                                }
                              },
                              icon: const Icon(
                                Icons.delete_sweep,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                              label: const Text(
                                '一键清空',
                                style: TextStyle(color: Colors.redAccent),
                              ),
                            ),
                          IconButton(
                            tooltip: _isMultiSelectMode ? '完成编辑' : '批量编辑',
                            onPressed: _toggleMultiSelectMode,
                            icon: Icon(
                              _isMultiSelectMode
                                  ? Icons.check
                                  : Icons.edit_outlined,
                              size: 20,
                            ),
                          ),
                          if (ctrl.activeSmartFilter != SmartFilter.calendar ||
                              ctrl.searchQuery.trim().isNotEmpty)
                            _sortButton(),
                          IconButton(
                            tooltip: '搜索任务',
                            icon: const Icon(Icons.search),
                            onPressed: () =>
                                setState(() => _showSearch = !_showSearch),
                          ),
                        ],
                ),
          body: isWide
              ? Row(
                  children: [
                    if (!_sidebarCollapsed) ...[
                      _buildSidebar(),
                      const VerticalDivider(width: 1),
                    ],
                    if (focus)
                      Expanded(child: page)
                    else if (ctrl.activeSmartFilter == SmartFilter.calendar &&
                        ctrl.searchQuery.trim().isEmpty)
                      Expanded(
                        child: _buildTaskListPane(isWide: true),
                      )
                    else ...[
                      Expanded(
                        flex: 5,
                        child: _buildTaskListPane(isWide: true),
                      ),
                      Expanded(
                        flex: 5,
                        child: selectedTask != null
                            ? TaskDetailPanel(
                                controller: ctrl,
                                task: selectedTask,
                              )
                            : Center(
                                child: Text(
                                  '点击左侧任务查看详情、子任务与图片/文件附件',
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withAlpha(130),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ],
                )
              : focus
                  ? page
                  : _buildTaskListPane(isWide: false),
          floatingActionButton: isWide || focus
              ? null
              : FloatingActionButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => AddTaskDialog(controller: ctrl),
                  ),
                  child: const Icon(Icons.add),
                ),
        );

        final scaffold = Stack(children: [
          base,
          Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                  child: Center(
                      child: ConfettiWidget(
                          confettiController: _confetti,
                          blastDirection: 1.57,
                          numberOfParticles: 8,
                          emissionFrequency: 0.08,
                          gravity: 0.35,
                          minimumSize: const Size(4, 4),
                          maximumSize: const Size(9, 7),
                          colors: [
                    Theme.of(context).colorScheme.primary,
                    Colors.amber,
                    Colors.tealAccent
                  ]))))
        ]);
        if (!isDesktop) return scaffold;

        return Focus(
          autofocus: true,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                HardwareKeyboard.instance.isControlPressed &&
                !HardwareKeyboard.instance.isAltPressed) {
              if (event.logicalKey == LogicalKeyboardKey.keyN) {
                showDialog<void>(
                  context: context,
                  builder: (_) => AddTaskDialog(controller: ctrl),
                );
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.keyF) {
                if (focus) ctrl.selectSmartFilter(SmartFilter.all);
                setState(() => _showSearch = true);
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.keyR) {
                _triggerSync();
                return KeyEventResult.handled;
              }
            }
            return KeyEventResult.ignored;
          },
          child: scaffold,
        );
      },
    );
  }
}

class _HoverableSidebarListItem extends StatefulWidget {
  final Widget Function(bool hovered) builder;

  const _HoverableSidebarListItem({required this.builder});

  @override
  State<_HoverableSidebarListItem> createState() =>
      _HoverableSidebarListItemState();
}

class _HoverableSidebarListItemState extends State<_HoverableSidebarListItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.builder(_hovered),
    );
  }
}
