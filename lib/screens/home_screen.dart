import 'dart:async';

import 'package:onschedule/language.dart';
import 'dart:io';
import '../services/update_service.dart';
import '../widgets/mobile_update_notice.dart';
import '../widgets/drifting_cloud.dart';
import '../widgets/focus_timer.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:confetti/confetti.dart';
import '../models/holiday_engine.dart';
import '../models/nav_module.dart';
import '../models/task_item.dart';
import '../widgets/countdown_view.dart';
import '../widgets/eisenhower_matrix_view.dart';
import '../widgets/fast_entry.dart';
import '../widgets/floating_focus_bar.dart';
import '../widgets/habit_view.dart';
import '../widgets/note_view.dart';
import '../widgets/review_sheet.dart';
import '../widgets/text_import_dialog.dart';
import '../widgets/today_timeline_view.dart';
import '../widgets/command_panel.dart';
import '../widgets/task_motion.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../widgets/home_sidebar.dart';

import '../widgets/task_context_menu.dart';
import '../services/desktop_service.dart';
import '../services/reminder_service.dart';
import '../state/app_controller.dart';
import '../widgets/add_task_dialog.dart';
import '../widgets/calendar_view.dart';
import '../widgets/course_timetable_view.dart';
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
  Widget _withUpdateNotice(
          Widget child) =>
      Platform.isAndroid || Platform.isWindows
          ? MobileUpdateNotice(
              desktop: Platform.isWindows,
              controller: widget.controller,
              child: child)
          : child;

  Timer? _dueRefresh;
  String? _dismissedHolidayBannerKey;
  final _clock = FocusClock();
  final _quickAddCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  bool _showSearch = false;
  bool _timelineMode = false;
  bool _miniFocusMode = false;
  bool? _sidebarVisible;
  bool get _taskView =>
      widget.controller.activeSmartFilter != SmartFilter.focus &&
      widget.controller.activeSmartFilter != SmartFilter.calendar &&
      widget.controller.activeSmartFilter != SmartFilter.courses &&
      widget.controller.activeSmartFilter != SmartFilter.matrix &&
      widget.controller.activeSmartFilter != SmartFilter.countdown &&
      widget.controller.activeSmartFilter != SmartFilter.habits &&
      widget.controller.activeSmartFilter != SmartFilter.notes;
  bool get _showDesktopSidebar => _sidebarVisible ?? _taskView;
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
    if (!MediaQuery.disableAnimationsOf(context) &&
        widget.controller.syncedPrefs.taskConfettiEnabled) {
      _confetti.play();
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.removeCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
        duration: const Duration(seconds: 3),
        content: Text(finish
            ? tr('今天的任务全部完成！', 'All done for today!')
            : tr('任务已完成', 'Task completed')),
        action: SnackBarAction(
            label: tr('撤销', 'Undo'),
            onPressed: () async {
              if (!await undo() && mounted) {
                messenger.showSnackBar(SnackBar(
                    content: Text(
                        tr('任务已变动，无法自动撤销', 'Task changed. Cannot undo.'))));
              }
            })));
  }

  static const _widgetChannel = MethodChannel('onschedule/widget');
  String? _pendingTask;
  Future<void> _takeInitialTask() async {
    try {
      final id = await _widgetChannel.invokeMethod<String>('initialTask');
      if (id != null && mounted) _queueWidgetTask(id);
    } on MissingPluginException {
      return;
    }
  }

  void _openCountdownFromWidget() {
    final ctrl = widget.controller;
    if (!ctrl.enabledModules.contains(NavModule.countdown)) {
      ctrl.updateEnabledModules([...ctrl.enabledModules, NavModule.countdown]);
    }
    ctrl.selectSmartFilter(SmartFilter.countdown);
  }

  void _queueWidgetTask(String id) {
    _pendingTask = id;
    widget.controller.removeListener(_openPendingTask);
    widget.controller.addListener(_openPendingTask);
    _openPendingTask();
  }

  void _openPendingTask() {
    final ctrl = widget.controller;
    if (ctrl.isLoading || _pendingTask == null) return;
    ctrl.removeListener(_openPendingTask);
    final id = _pendingTask!;
    _pendingTask = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!ctrl.widgetTasks.any((task) => task.id == id)) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      _searchCtrl.clear();
      _showSearch = false;
      ctrl.setSearchQuery('');
      ctrl.selectSmartFilter(SmartFilter.all);
      _openTaskEditor(id, MediaQuery.sizeOf(context).width >= 900);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void initState() {
    super.initState();
    _dueRefresh = Timer.periodic(
        const Duration(seconds: 20), (_) => widget.controller.refreshDay());
    _clock.loadDurations();
    _clock.applySyncedPrefs(widget.controller.syncedPrefs);
    _clock.onEnd = () => announceFocus(context, _clock);
    _clock.onSessionComplete = (sec, mode) {
      widget.controller.recordFocusSession(
        taskId: _clock.taskId,
        taskTitle: _clock.title,
        durationSeconds: sec,
        mode: mode,
      );
    };
    widget.controller.completionNotice = _completed;
    widget.controller.onAlarmNotice = (message, {isWarning = false}) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          duration: Duration(seconds: isWarning ? 4 : 2),
          content: Text(message),
          action: isWarning && Platform.isAndroid
              ? SnackBarAction(
                  label: tr('去授权', 'Grant'),
                  onPressed: () async {
                    await ReminderService.instance
                        .requestExact(widget.controller.allTasks);
                    await widget.controller.refreshBuiltInAlarmsNow();
                  },
                )
              : null,
        ),
      );
    };
    if (Platform.isAndroid) {
      _widgetChannel.setMethodCallHandler((call) async {
        if (call.method == 'openTask') {
          _queueWidgetTask(call.arguments as String);
        } else if (call.method == 'openCountdown') {
          _openCountdownFromWidget();
        } else if (call.method == 'onSharedContent' && mounted) {
          final args = call.arguments as Map?;
          final text = args?['text'] as String?;
          final imagePath = args?['imagePath'] as String?;
          if ((text != null && text.isNotEmpty) ||
              (imagePath != null && imagePath.isNotEmpty)) {
            openTextImportDialog(
              context,
              widget.controller,
              initialText: text,
              initialImagePath: imagePath,
            );
          }
        }
      });
      _takeInitialTask();
      _widgetChannel.invokeMethod<bool>('initialCountdown').then((pending) {
        if (pending == true && mounted) _openCountdownFromWidget();
      }).catchError((_) {});
      _widgetChannel.invokeMethod<Map>('initialShare').then((data) {
        if (data == null || !mounted) return;
        final text = data['text'] as String?;
        final imagePath = data['imagePath'] as String?;
        if ((text != null && text.isNotEmpty) ||
            (imagePath != null && imagePath.isNotEmpty)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            openTextImportDialog(
              context,
              widget.controller,
              initialText: text,
              initialImagePath: imagePath,
            );
          });
        }
      }).catchError((_) {});
    }
    if (Platform.isWindows) _register();
    WidgetsBinding.instance.addObserver(this);
    DesktopService.instance.initTray(
      onSync: _triggerSync,
      onWindowShown: () => widget.controller.syncIfDue(),
    );
    ReminderService.instance.startForegroundWatcher(
      getTasks: () => widget.controller.allTasks,
      getHolidayEvents: () => widget.controller.upcomingHolidayNotifications,
      onReminderTriggered: (tasks) {
        if (!mounted) return;
        if (tasks.length > 1) {
          showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                      title: Text(tr('任务提醒 · ${tasks.length}',
                          'Reminders · ${tasks.length}')),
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
                            child: Text(tr('知道了', 'OK')))
                      ]));
          return;
        }
        final task = tasks.single;
        showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.notifications_active, color: Color(0xFF4772FA)),
                SizedBox(width: 8),
                Text(tr('任务提醒', 'Task reminder')),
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
                child: Text(tr('知道了', 'OK')),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.controller.toggleTaskCompleted(task);
                },
                child: Text(tr('标记完成', 'Mark done')),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      widget.controller.flushPendingSync();
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _clock.tick(DateTime.now());
      widget.controller.refreshDay();
      if (Platform.isAndroid) {
        unawaited(widget.controller.refreshBuiltInAlarmsNow());
      }
      UpdateService.instance.poll();
      widget.controller.syncIfDue();
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) {
      _widgetChannel.setMethodCallHandler(null);
    }
    widget.controller.onAlarmNotice = null;
    widget.controller.removeListener(_openPendingTask);
    widget.controller.completionNotice = null;
    _dueRefresh?.cancel();
    _clock.dispose();
    _confetti.dispose();
    if (Platform.isWindows) hotKeyManager.unregister(_shortcut);
    WidgetsBinding.instance.removeObserver(this);
    _quickAddCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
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
    if (!await confirmRemoval(
            context, tr('共 ${targets.length} 条任务', 'Tasks: ${targets.length}'),
            permanent: inTrash) ||
        !mounted) {
      return;
    }
    await widget.controller.deleteTasksBatch(targets);
    if (!mounted) return;
    setState(() {
      _batchSelectedIds.clear();
      _isMultiSelectMode = false;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            inTrash
                ? tr('已彻底删除 ${targets.length} 条任务',
                    'Permanently deleted ${targets.length} tasks')
                : tr('已将 ${targets.length} 条任务移入回收站',
                    'Moved ${targets.length} tasks to Trash'),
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
          content: Text(tr('已从回收站恢复 ${targets.length} 条任务',
              'Restored ${targets.length} tasks')),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openSyncSettings() =>
      openSyncSettings(context, widget.controller);

  Future<void> _triggerSync() async {
    if (!widget.controller.webDavConfig.isConfigured) {
      await openSyncSettings(context, widget.controller, page: PrefPage.data);
      return;
    }
    final res = await widget.controller.syncNow(
        confirm: (warning, action, {remember}) async {
      if (!mounted) return false;
      return await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                    title: Text(tr('确认同步', 'Confirm sync')),
                    content: Text(warning),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text(tr('取消', 'Cancel'))),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text(action)),
                      if (remember != null)
                        FilledButton(
                            onPressed: () {
                              remember();
                              Navigator.pop(ctx, true);
                            },
                            child: Text(tr('允许并记住', 'Allow and remember'))),
                    ],
                  )) ??
          false;
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        duration: Duration(seconds: res.success ? 2 : 8),
      ),
    );
  }

  bool _settings = false;
  String? _lastList;
  SmartFilter _lastFilter = SmartFilter.today;

  NavModule get _activeModule {
    if (_settings) return NavModule.settings;
    return switch (widget.controller.activeSmartFilter) {
      SmartFilter.calendar => NavModule.calendar,
      SmartFilter.courses => NavModule.courses,
      SmartFilter.focus => NavModule.focus,
      SmartFilter.matrix => NavModule.matrix,
      SmartFilter.countdown => NavModule.countdown,
      SmartFilter.habits => NavModule.habits,
      SmartFilter.notes => NavModule.notes,
      _ => NavModule.tasks,
    };
  }

  void _navigateModule(NavModule module) {
    final c = widget.controller;
    if (module == NavModule.settings &&
        MediaQuery.sizeOf(context).width >= 900) {
      _openSyncSettings();
      return;
    }
    if (c.activeSmartFilter != SmartFilter.calendar &&
        c.activeSmartFilter != SmartFilter.courses &&
        c.activeSmartFilter != SmartFilter.focus &&
        c.activeSmartFilter != SmartFilter.matrix &&
        c.activeSmartFilter != SmartFilter.countdown &&
        c.activeSmartFilter != SmartFilter.habits &&
        c.activeSmartFilter != SmartFilter.notes) {
      _lastList = c.activeListId;
      _lastFilter = c.activeSmartFilter ?? SmartFilter.today;
    }
    setState(() {
      _settings = module == NavModule.settings;
      _showSearch = false;
      _searchCtrl.clear();
      _batchSelectedIds.clear();
      _isMultiSelectMode = false;
    });
    c.setSearchQuery('');
    if (module == NavModule.settings) return;
    if (module == NavModule.tasks &&
        _lastList != null &&
        c.getListById(_lastList) != null) {
      c.selectList(_lastList!);
      return;
    }
    if (module == NavModule.focus) _clock.suggest(c.selectedTask);
    c.selectSmartFilter(switch (module) {
      NavModule.tasks => _lastFilter,
      NavModule.calendar => SmartFilter.calendar,
      NavModule.courses => SmartFilter.courses,
      NavModule.focus => SmartFilter.focus,
      NavModule.matrix => SmartFilter.matrix,
      NavModule.countdown => SmartFilter.countdown,
      NavModule.habits => SmartFilter.habits,
      NavModule.notes => SmartFilter.notes,
      NavModule.settings => _lastFilter,
    });
  }

  void _navigate(int index) {
    const order = [
      NavModule.tasks,
      NavModule.calendar,
      NavModule.courses,
      NavModule.focus,
      NavModule.settings,
    ];
    if (index >= 0 && index < order.length) {
      _navigateModule(order[index]);
    }
  }

  Future<void> _openMoreModulesSheet(List<NavModule> overflow) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in overflow)
              ListTile(
                leading: Icon(m.icon),
                title: Text(m.label),
                subtitle: Text(m.description),
                selected: _activeModule == m,
                onTap: () => Navigator.of(ctx).pop('mod:${m.name}'),
              ),
            const Divider(height: 8),
            ListTile(
              leading: const Icon(Icons.widgets_outlined),
              title: Text(tr('管理功能模块', 'Customize modules')),
              onTap: () => Navigator.of(ctx).pop('settings:modules'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || picked == null) return;
    if (picked == 'settings:modules') {
      await openSyncSettings(context, widget.controller,
          page: PrefPage.modules);
      return;
    }
    if (picked.startsWith('mod:')) {
      final name = picked.substring(4);
      for (final m in NavModule.values) {
        if (m.name == name) {
          _navigateModule(m);
          return;
        }
      }
    }
  }

  Widget _sidebarHandle() {
    final cs = Theme.of(context).colorScheme;
    final open = _showDesktopSidebar;
    const handleSize = Size(32, 64);
    return SizedBox(
        width: handleSize.width,
        child: Stack(alignment: Alignment.center, children: [
          const VerticalDivider(width: 1),
          IconButton(
            tooltip: open
                ? tr('收起侧栏', 'Collapse sidebar')
                : tr('展开侧边栏', 'Open sidebar'),
            style: IconButton.styleFrom(
              minimumSize: handleSize,
              padding: EdgeInsets.zero,
              shape: const StadiumBorder(),
              side: BorderSide(color: cs.outlineVariant),
              backgroundColor: cs.surface,
              foregroundColor: open ? cs.primary : cs.onSurfaceVariant,
            ),
            icon: Icon(
                open ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                size: 26),
            onPressed: () => setState(() => _sidebarVisible = !open),
          )
        ]));
  }

  Widget _navigation(bool wide) {
    final active = _activeModule;
    final enabled = widget.controller.enabledModules;
    final cs = Theme.of(context).colorScheme;
    if (wide) {
      final topModules =
          enabled.where((m) => m != NavModule.settings).toList();
      ButtonStyle railStyle(bool isActive) => IconButton.styleFrom(
            backgroundColor: isActive ? cs.primary : Colors.transparent,
            foregroundColor: isActive ? cs.onPrimary : cs.onSurfaceVariant,
            fixedSize: const Size(36, 64),
            minimumSize: Size.zero,
            padding: EdgeInsets.zero,
            shape: const StadiumBorder(),
          );
      return Material(
          color: cs.surfaceContainerHigh,
          child: SizedBox(
              width: 56,
              child: Column(children: [
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.only(top: 12),
                    buildDefaultDragHandles: false,
                    proxyDecorator: (child, index, animation) => Material(
                      color: Colors.transparent,
                      child: child,
                    ),
                    itemCount: topModules.length,
                    onReorder: (oldIndex, newIndex) {
                      final nextTop = List<NavModule>.from(topModules);
                      if (newIndex > oldIndex) newIndex -= 1;
                      final moved = nextTop.removeAt(oldIndex);
                      nextTop.insert(newIndex, moved);
                      final next = [
                        ...nextTop,
                        if (enabled.contains(NavModule.settings))
                          NavModule.settings,
                      ];
                      widget.controller.updateEnabledModules(next);
                    },
                    itemBuilder: (_, index) {
                      final m = topModules[index];
                      return Padding(
                        key: ValueKey('rail_${m.name}'),
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Center(
                          child: ReorderableDragStartListener(
                            index: index,
                            child: IconButton(
                              tooltip: m.label,
                              style: railStyle(m == active),
                              onPressed: () => _navigateModule(m),
                              icon: Icon(m.icon, size: 22),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                IconButton(
                    tooltip: NavModule.settings.label,
                    style: railStyle(active == NavModule.settings),
                    onPressed: () => _navigateModule(NavModule.settings),
                    icon: Icon(NavModule.settings.icon, size: 22)),
                const SizedBox(height: 4),
              ])));
    }

    final nonSettings =
        enabled.where((m) => m != NavModule.settings).toList();
    final hasOverflow = nonSettings.length > 4;
    final visible =
        hasOverflow ? nonSettings.take(3).toList() : nonSettings;
    final overflow =
        hasOverflow ? nonSettings.skip(3).toList() : const <NavModule>[];
    final moreIdx = visible.length;
    final settingsIdx = visible.length + (hasOverflow ? 1 : 0);
    final activeInVisible = visible.indexOf(active);
    final selectedIndex = active == NavModule.settings
        ? settingsIdx
        : activeInVisible >= 0
            ? activeInVisible
            : (hasOverflow ? moreIdx : 0);

    return NavigationBar(
        height: 64,
        elevation: 0,
        backgroundColor: cs.surface,
        indicatorColor: cs.primary.withAlpha(27),
        selectedIndex: selectedIndex,
        onDestinationSelected: (i) {
          if (i == settingsIdx) {
            _navigateModule(NavModule.settings);
          } else if (hasOverflow && i == moreIdx) {
            _openMoreModulesSheet(overflow);
          } else if (i < visible.length) {
            _navigateModule(visible[i]);
          }
        },
        destinations: [
          for (var i = 0; i < visible.length; i++)
            NavigationDestination(
                icon: Icon(
                  visible[i].icon,
                  color: i == selectedIndex ? cs.primary : cs.outline,
                ),
                label: visible[i].label),
          if (hasOverflow)
            NavigationDestination(
                icon: Icon(
                  Icons.more_horiz_rounded,
                  color: selectedIndex == moreIdx ? cs.primary : cs.outline,
                ),
                label: tr('更多', 'More')),
          NavigationDestination(
              icon: Icon(
                NavModule.settings.icon,
                color: selectedIndex == settingsIdx ? cs.primary : cs.outline,
              ),
              label: NavModule.settings.label),
        ]);
  }

  Widget _buildSidebar({bool inDrawer = false}) => HomeSidebar(
        ctrl: widget.controller,
        inDrawer: inDrawer,
        onSettings: () => _navigate(4),
        onAccount: () => openSyncSettings(context, widget.controller,
            page: PrefPage.account),
        onSearch: () {
          if ([
            SmartFilter.calendar,
            SmartFilter.courses,
            SmartFilter.focus,
            SmartFilter.matrix,
            SmartFilter.countdown,
          ].contains(widget.controller.activeSmartFilter)) {
            widget.controller.selectSmartFilter(SmartFilter.all);
          }
          setState(() => _showSearch = true);
        },
        onNavigate: () {
          setState(() {
            _settings = false;
            _showSearch = false;
            _searchCtrl.clear();
            _isMultiSelectMode = false;
            _batchSelectedIds.clear();
          });
          widget.controller.setSearchQuery('');
        },
      );

  Future<void> _chooseTaskSort() async {
    final ctrl = widget.controller;
    Widget choices(BuildContext ctx) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final mode in TaskSort.values)
            ListTile(
                title: Text(mode.label),
                selected: ctrl.taskSort == mode,
                trailing: ctrl.taskSort == mode
                    ? const Icon(Icons.check, size: 18)
                    : null,
                onTap: () => Navigator.pop(ctx, mode))
        ]));
    final sort = await (MediaQuery.sizeOf(context).width >= 900
        ? showDialog<TaskSort>(
            context: context,
            builder: (ctx) => SimpleDialog(
                title: Text(tr('排序', 'Sort')), children: [choices(ctx)]))
        : showModalBottomSheet<TaskSort>(context: context, builder: choices));
    if (sort != null && mounted) {
      ctrl.setTaskSort(sort);
    }
  }

  void _commands() {
    commandPanel(context, widget.controller,
        (id) => _openTaskEditor(id, MediaQuery.sizeOf(context).width >= 900),
        () {
      _searchCtrl.clear();
      widget.controller.setSearchQuery('');
      setState(() {
        _showSearch = false;
        _isMultiSelectMode = false;
        _batchSelectedIds.clear();
      });
    });
  }

  Widget _taskActions() {
    final ctrl = widget.controller;
    Widget menuLabel(IconData icon, String text) => Row(children: [
          Icon(icon,
              size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 14),
          Text(text)
        ]);
    return ListenableBuilder(
        listenable: ctrl.syncChanges,
        builder: (_, child) {
          final failed = ctrl.lastSyncFailed ||
              !ctrl.webDavConfig.isConfigured ||
              ctrl.webDavConfig.lastSyncAt == null;
          return Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                tooltip: ctrl.isSyncing
                    ? tr('同步中', 'Syncing')
                    : ctrl.lastSyncFailed
                        ? tr('同步失败，点击重试', 'Sync failed. Retry')
                        : tr('云同步', 'Sync'),
                onPressed: ctrl.isSyncing ? null : _triggerSync,
                icon: ctrl.isSyncing
                    ? const DriftingCloud()
                    : Icon(
                        failed ? Icons.cloud_queue : Icons.cloud_done_rounded,
                        color: failed
                            ? const Color(0xffeab72d)
                            : const Color(0xff72cd9c),
                        size: 23)),
            if (ctrl.activeSmartFilter != SmartFilter.calendar ||
                ctrl.searchQuery.isNotEmpty)
              PopupMenuButton<String>(
                  icon: Platform.isAndroid
                      ? const UpdateBadge(child: Icon(Icons.more_horiz_rounded))
                      : const Icon(Icons.more_horiz_rounded),
                  position: PopupMenuPosition.under,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  tooltip: tr('更多操作', 'More actions'),
                  onSelected: (action) async {
                    if (action == 'sort') {
                      await _chooseTaskSort();
                      return;
                    }
                    if (action == 'edit') {
                      _toggleMultiSelectMode();
                      return;
                    }
                    if (action == 'extract') {
                      await openTextImportDialog(context, ctrl);
                      return;
                    }
                    if (action == 'evening') {
                      await openEveningCheckInSheet(context, ctrl);
                      return;
                    }
                    if (action == 'review') {
                      await openPeriodicReviewPage(context, ctrl);
                      return;
                    }
                    if (action == 'settings') {
                      await openSyncSettings(
                        context,
                        ctrl,
                        page: PrefPage.taskSettings,
                      );
                    }
                  },
                  itemBuilder: (_) => [
                        PopupMenuItem(
                            value: 'sort',
                            child: menuLabel(Icons.sort, tr('排序', 'Sort'))),
                        PopupMenuItem(
                            value: 'edit',
                            child: menuLabel(
                                Icons.edit_outlined,
                                _isMultiSelectMode
                                    ? tr('完成编辑', 'Done')
                                    : tr('编辑', 'Edit'))),
                        PopupMenuItem(
                            value: 'extract',
                            child: menuLabel(Icons.auto_fix_high_rounded,
                                tr('文本/截图识别', 'Extract tasks'))),
                        if (ctrl.syncedPrefs.eveningCheckInEnabled)
                          PopupMenuItem(
                              value: 'evening',
                              child: menuLabel(Icons.bedtime_outlined,
                                  tr('睡前收尾', 'Evening check-in'))),
                        if (ctrl.syncedPrefs.periodicReviewEnabled)
                          PopupMenuItem(
                              value: 'review',
                              child: menuLabel(Icons.insights_outlined,
                                  tr('周期复盘', 'Periodic review'))),
                        PopupMenuItem(
                            value: 'settings',
                            child: menuLabel(Icons.settings_outlined,
                                tr('任务设置', 'Task settings'))),
                      ]),
          ]);
        });
  }

  void _openTaskEditor(String taskId, bool isWide) {
    final ctrl = widget.controller;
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

  Widget _buildTaskListPane({required bool isWide}) {
    final ctrl = widget.controller;
    final tasks = ctrl.visibleTasks;
    final cs = Theme.of(context).colorScheme;

    void openTaskEditor(String taskId) => _openTaskEditor(taskId, isWide);
    final inTrash = ctrl.activeSmartFilter == SmartFilter.trash;
    final inCalendar = ctrl.activeSmartFilter == SmartFilter.calendar &&
        ctrl.searchQuery.trim().isEmpty;

    Widget tile(TaskItem task) {
      final subtasks = ctrl.subtasksForTask(task.id);
      final attachments = ctrl.attachmentsForTask(task.id);
      return TaskMotion(
          key: ValueKey(task.id),
          entering: ctrl.isNew(task.id),
          leaving: ctrl.hideCompleted && ctrl.isCompleting(task.id),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 0),
              child: GestureDetector(
                  onLongPressStart: Platform.isAndroid
                      ? (d) => showTaskContextMenu(
                          context, widget.controller, task, d.globalPosition)
                      : null,
                  child: TaskTile(
                    isCompleting: ctrl.isCompleting(task.id),
                    alarmBadge: ctrl.alarmBadgeForTask(task),
                    task: task,
                    list: ctrl.getListById(task.listId),
                    subtaskCount: subtasks.length,
                    completedSubtaskCount:
                        subtasks.where((s) => s.isCompleted).length,
                    attachmentCount: attachments.length,
                    isSelected: isWide && ctrl.selectedTaskId == task.id,
                    isMultiSelectMode: _isMultiSelectMode,
                    isCheckedForBatch: _batchSelectedIds.contains(task.id),
                    onToggle: () => ctrl.toggleTaskCompleted(task),
                    onSecondaryTapDown: (Platform.isWindows ||
                            Platform.isMacOS ||
                            Platform.isLinux)
                        ? (d) => showTaskContextMenu(
                              context,
                              widget.controller,
                              task,
                              d.globalPosition,
                            )
                        : null,
                    onTap: () {
                      if (_isMultiSelectMode) {
                        setState(() {
                          if (_batchSelectedIds.contains(task.id)) {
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
    }

    final listContent = Column(
      children: [
        if (ctrl.saveError != null || ctrl.syncWarning != null)
          Material(
              color: cs.errorContainer,
              child: ListTile(
                  title: Text(ctrl.saveError ?? ctrl.syncWarning!),
                  trailing: TextButton(
                      onPressed: ctrl.saveError != null
                          ? ctrl.retryText
                          : _openSyncSettings,
                      child: Text(ctrl.saveError != null
                          ? tr('重试', 'Retry')
                          : tr('设置', 'Settings'))))),
        if (isWide)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
            child: Row(
              children: [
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
                _taskActions(),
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
                hintText: tr('搜索任务标题或备注…', 'Search titles or notes…'),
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
              onOpenSettings: () => openSyncSettings(
                context,
                ctrl,
                page: PrefPage.calendarSettings,
              ),
            ),
          )
        else ...[
          if (ctrl.activeSmartFilter == SmartFilter.today &&
              ctrl.searchQuery.trim().isEmpty) ...[
            if (_activeHolidayBanner(ctrl) != null)
              _buildHolidayBanner(context, ctrl, _activeHolidayBanner(ctrl)!),
            if (ctrl.syncedPrefs.showTodayCoursesBanner)
              TodayCoursesBanner(
                controller: ctrl,
                onOpenTimetable: () => _navigate(2),
              ),
            if (!_isMultiSelectMode)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                    segments: [
                      ButtonSegment(
                        value: false,
                        icon: const Icon(Icons.view_list_rounded, size: 16),
                        label: Text(tr('列表', 'List')),
                      ),
                      ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.view_timeline_outlined, size: 16),
                        label: Text(tr('时间轴', 'Timeline')),
                      ),
                    ],
                    selected: {_timelineMode},
                    onSelectionChanged: (s) =>
                        setState(() => _timelineMode = s.first),
                  ),
                ),
              ),
          ],
          if (_isMultiSelectMode)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: cs.primaryContainer.withAlpha(140),
              child: Row(
                children: [
                  Text(
                    tr('已选 ${_batchSelectedIds.length} 项',
                        '${_batchSelectedIds.length} selected'),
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
                          ? tr('取消全选', 'Deselect all')
                          : tr('全选', 'Select all'),
                    ),
                  ),
                  if (inTrash) ...[
                    const SizedBox(width: 4),
                    OutlinedButton.icon(
                      onPressed: _batchSelectedIds.isEmpty
                          ? null
                          : _restoreSelectedBatch,
                      icon: const Icon(Icons.restore_from_trash, size: 18),
                      label: Text(tr('恢复', 'Restore')),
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
                    label: Text(inTrash
                        ? tr('彻底删除', 'Delete forever')
                        : tr('一键删除', 'Delete')),
                  ),
                ],
              ),
            ),
          if (ctrl.activeSmartFilter == SmartFilter.completed &&
              tasks.isNotEmpty)
            Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                    onPressed: () async {
                      if (await confirmRemoval(
                          context, tr('全部已完成任务', 'All completed tasks'),
                          permanent: false)) {
                        await ctrl.clearCompletedTasks();
                      }
                    },
                    child: Text(tr('一键清空', 'Clear all')))),
          if (isWide || inTrash)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              child: Row(
                children: [
                  if (inTrash) ...[
                    Expanded(
                      child: Text(
                        tr('回收站中的任务在这里删除后才会彻底清除',
                            'Deleting tasks here is permanent'),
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
                          final trash =
                              ctrl.allTasks.where((t) => t.isTrashed).toList();
                          if (!await confirmRemoval(
                              context,
                              tr('回收站中的 ${trash.length} 条任务和附件将无法恢复。',
                                  'Permanently remove ${trash.length} tasks and their files?'))) {
                            return;
                          }
                          await ctrl.deleteTasksBatch(trash);
                          final n = trash.length;
                          if (mounted && n > 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(tr('已彻底清空回收站（$n 条任务）',
                                      'Emptied Trash ($n tasks)'))),
                            );
                          }
                        },
                        icon: const Icon(
                          Icons.delete_forever,
                          size: 18,
                          color: Colors.redAccent,
                        ),
                        label: Text(
                          tr('清空回收站', 'Empty Trash'),
                          style: TextStyle(color: Colors.redAccent),
                        ),
                      ),
                  ] else ...[
                    Expanded(
                        child: FastEntry(ctrl: ctrl, input: _quickAddCtrl)),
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
                          !isWide &&
                                  !inTrash &&
                                  ctrl.activeSmartFilter !=
                                      SmartFilter.completed &&
                                  !_showSearch
                              ? tr("没有任务，点击 ＋ 添加", "No tasks. Tap + to add")
                              : tr("没有任务", "No tasks"),
                          style: TextStyle(color: cs.onSurface.withAlpha(140)),
                        ),
                      ],
                    ),
                  )
                : (ctrl.activeSmartFilter == SmartFilter.today &&
                        ctrl.searchQuery.trim().isEmpty &&
                        !_isMultiSelectMode &&
                        _timelineMode)
                    ? TodayTimelineView(
                        controller: ctrl,
                        tasks: tasks,
                        onOpenTask: (t) => openTaskEditor(t.id),
                        onAddAtSlot: (slotTime) async {
                          if (isWide) {
                            await showDialog<void>(
                              context: context,
                              builder: (_) => AddTaskDialog(
                                controller: ctrl,
                                initialDueDate: slotTime,
                                initialReminderAt: slotTime,
                              ),
                            );
                          } else {
                            await showModalBottomSheet<void>(
                              context: context,
                              useSafeArea: true,
                              isScrollControlled: true,
                              builder: (_) => AddTaskDialog(
                                controller: ctrl,
                                sheet: true,
                                initialDueDate: slotTime,
                                initialReminderAt: slotTime,
                              ),
                            );
                          }
                        },
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 80),
                        itemCount: tasks.length,
                        itemBuilder: (_, index) {
                          final task = tasks[index];
                          return tile(task);
                        },
                      ),
          ),
        ],
      ],
    );

    if (inCalendar) return listContent;
    return Container(
      color: cs.surface,
      child: listContent,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([widget.controller, _clock]),
      builder: (context, _) {
        final ctrl = widget.controller;
        if (ctrl.loadError != null) {
          return Scaffold(
              body: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(ctrl.loadError!),
            FilledButton(
                onPressed: ctrl.initialize, child: Text(tr('重试', 'Retry')))
          ])));
        }
        if (ctrl.isLoading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final width = MediaQuery.of(context).size.width;
        final isWide = width >= 900 && !Platform.isAndroid;
        final selectedTask = ctrl.selectedTask;
        final isDesktop =
            Platform.isWindows || Platform.isMacOS || Platform.isLinux;

        final focus = ctrl.activeSmartFilter == SmartFilter.focus;
        final inCourses = ctrl.activeSmartFilter == SmartFilter.courses;
        final inMatrix = ctrl.activeSmartFilter == SmartFilter.matrix;
        final inCountdown = ctrl.activeSmartFilter == SmartFilter.countdown;
        final inHabits = ctrl.activeSmartFilter == SmartFilter.habits;
        final inNotes = ctrl.activeSmartFilter == SmartFilter.notes;
        if (_miniFocusMode && Platform.isWindows) {
          return FloatingFocusBar(
            clock: _clock,
            controller: ctrl,
            onRestore: () async {
              await DesktopService.instance.exitMiniFocusMode();
              if (mounted) setState(() => _miniFocusMode = false);
            },
          );
        }
        void openTaskDetail(TaskItem task) {
          ctrl.selectTask(task.id);
          if (!isWide) {
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => FractionallySizedBox(
                heightFactor: 0.9,
                child: TaskDetailPanel(
                  controller: ctrl,
                  task: task,
                  isFullScreen: true,
                ),
              ),
            );
          }
        }
        final page = FocusPage(
            clock: _clock,
            controller: ctrl,
            wide: isWide,
            onClose: () => _navigate(0),
            onOpenSettings: () => openSyncSettings(
              context,
              ctrl,
              page: PrefPage.focusSettings,
            ),
            onEnterFloatingBar: Platform.isWindows
                ? () async {
                    setState(() => _miniFocusMode = true);
                    await DesktopService.instance.enterMiniFocusMode();
                  }
                : null);
        final immersive = focus && _clock.started && !_settings;
        final fab = !isWide &&
            !_settings &&
            !_isMultiSelectMode &&
            !_showSearch &&
            !const [
              SmartFilter.focus,
              SmartFilter.courses,
              SmartFilter.matrix,
              SmartFilter.countdown,
              SmartFilter.habits,
              SmartFilter.notes,
              SmartFilter.trash,
              SmartFilter.completed,
              SmartFilter.calendar
            ].contains(ctrl.activeSmartFilter);
        final base = Scaffold(
          bottomNavigationBar: isWide || immersive ? null : _navigation(false),
          floatingActionButton: fab
              ? FloatingActionButton(
                  shape: const CircleBorder(),
                  backgroundColor: const Color(0xff4772fa),
                  foregroundColor: Colors.white,
                  tooltip: tr('添加任务', 'Add task'),
                  onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      useSafeArea: true,
                      isScrollControlled: true,
                      builder: (_) =>
                          AddTaskDialog(controller: ctrl, sheet: true)),
                  child: const Icon(Icons.add, size: 32))
              : null,
          drawer: isWide ? null : Drawer(child: _buildSidebar(inDrawer: true)),
          appBar: isWide ||
                  ((focus || inCourses || inMatrix || inCountdown) &&
                      !_settings)
              ? null
              : AppBar(
                  leading: Platform.isAndroid
                      ? Builder(
                          builder: (ctx) {
                            final cs = Theme.of(ctx).colorScheme;
                            final hasOverdue =
                                ctrl.countForSmartFilter(SmartFilter.overdue) >
                                    0;
                            return Padding(
                              padding: const EdgeInsets.only(left: 10),
                              child: Center(
                                child: Material(
                                  color: hasOverdue
                                      ? cs.errorContainer
                                      : cs.surfaceContainerHighest,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () => Scaffold.of(ctx).openDrawer(),
                                    child: Tooltip(
                                      message: MaterialLocalizations.of(ctx)
                                          .openAppDrawerTooltip,
                                      child: SizedBox(
                                        width: 38,
                                        height: 38,
                                        child: Center(
                                          child: UpdateBadge(
                                            child: Icon(
                                              Icons.menu,
                                              size: 21,
                                              color: hasOverdue
                                                  ? cs.error
                                                  : cs.onSurface,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          })
                      : null,
                  title: Text(_settings
                      ? tr("设置", "Settings")
                      : ctrl.currentSectionTitle),
                  actions: focus ||
                          inCourses ||
                          inMatrix ||
                          inCountdown ||
                          inHabits ||
                          inNotes ||
                          _settings
                      ? null
                      : [
                          _taskActions(),
                        ],
                ),
          body: _withUpdateNotice(isWide
              ? Row(
                  children: [
                    _navigation(true),
                    if (_showDesktopSidebar) _buildSidebar(),
                    _sidebarHandle(),
                    if (focus)
                      Expanded(child: page)
                    else if (inCourses)
                      Expanded(child: CourseTimetableView(controller: ctrl))
                    else if (inCountdown)
                      Expanded(child: CountdownView(controller: ctrl, wide: true))
                    else if (inHabits)
                      Expanded(
                        child: HabitView(
                          controller: ctrl,
                          onOpenSettings: () => openSyncSettings(
                            context,
                            ctrl,
                            page: PrefPage.habitSettings,
                          ),
                        ),
                      )
                    else if (inNotes)
                      Expanded(
                        child: NoteView(
                          controller: ctrl,
                          onOpenSettings: () => openSyncSettings(
                            context,
                            ctrl,
                            page: PrefPage.noteSettings,
                          ),
                        ),
                      )
                    else if (inMatrix) ...[
                      Expanded(
                        flex: 5,
                        child: EisenhowerMatrixView(
                          controller: ctrl,
                          wide: true,
                          onSelectTask: openTaskDetail,
                          onOpenSettings: () => openSyncSettings(
                            context,
                            ctrl,
                            page: PrefPage.matrixSettings,
                          ),
                        ),
                      ),
                      if (selectedTask != null) ...[
                        const VerticalDivider(width: 1),
                        SizedBox(
                            width: (width * .32).clamp(310.0, 480.0),
                            child: TaskDetailPanel(
                                controller: ctrl, task: selectedTask))
                      ],
                    ]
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
                      if (selectedTask != null) ...[
                        const VerticalDivider(width: 1),
                        SizedBox(
                            width: (width * .32).clamp(310.0, 480.0),
                            child: TaskDetailPanel(
                                controller: ctrl, task: selectedTask))
                      ],
                    ],
                  ],
                )
              : _settings
                  ? SettingsHub(ctrl)
                  : focus
                      ? page
                      : inCourses
                          ? SafeArea(child: CourseTimetableView(controller: ctrl))
                          : inMatrix
                              ? SafeArea(
                                  child: EisenhowerMatrixView(
                                    controller: ctrl,
                                    wide: false,
                                    onSelectTask: openTaskDetail,
                                    onOpenSettings: () => openSyncSettings(
                                      context,
                                      ctrl,
                                      page: PrefPage.matrixSettings,
                                    ),
                                  ),
                                )
                              : inCountdown
                                  ? SafeArea(
                                      child: CountdownView(
                                        controller: ctrl,
                                        wide: false,
                                      ),
                                    )
                                  : inHabits
                                      ? SafeArea(
                                          child: HabitView(
                                            controller: ctrl,
                                            onOpenSettings: () =>
                                                openSyncSettings(
                                              context,
                                              ctrl,
                                              page: PrefPage.habitSettings,
                                            ),
                                          ),
                                        )
                                      : inNotes
                                          ? SafeArea(
                                              child: NoteView(
                                                controller: ctrl,
                                                onOpenSettings: () =>
                                                    openSyncSettings(
                                                  context,
                                                  ctrl,
                                                  page: PrefPage.noteSettings,
                                                ),
                                              ),
                                            )
                                          : _buildTaskListPane(isWide: false)),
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
              if (event.logicalKey == LogicalKeyboardKey.keyK) {
                _commands();
                return KeyEventResult.handled;
              }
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

  TodayHolidayBannerInfo? _activeHolidayBanner(AppController ctrl) {
    final banner = HolidayEngine.todayBanner(DateTime.now(), ctrl.holidayPrefs);
    if (banner == null || banner.key == _dismissedHolidayBannerKey) {
      return null;
    }
    return banner;
  }

  Widget _buildHolidayBanner(
    BuildContext context,
    AppController ctrl,
    TodayHolidayBannerInfo info,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.primary.withValues(alpha: 0.2)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _openCountdownFromWidget,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Text(info.emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      info.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: cs.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    Text(
                      info.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                cs.onPrimaryContainer.withValues(alpha: 0.85),
                          ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr('知道了', 'Dismiss'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: cs.onPrimaryContainer,
                ),
                onPressed: () =>
                    setState(() => _dismissedHolidayBannerKey = info.key),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
