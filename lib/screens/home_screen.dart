import 'package:intl/intl.dart';
import 'package:onschedule/language.dart';
import 'dart:io';
import '../services/update_service.dart';
import '../widgets/update_panel.dart';
import '../widgets/mobile_update_notice.dart';
import '../widgets/focus_timer.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:confetti/confetti.dart';
import '../models/planning.dart';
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
    if (Platform.isAndroid) return;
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
        content: Text(tr('如期清单 $next 已下载', 'OnSchedule $next downloaded')),
        action: SnackBarAction(
            label: tr('查看更新', 'View update'),
            onPressed: () => confirmUpdate(context, widget.controller))));
  }

  Widget _withMobileNotice(Widget child) => Platform.isAndroid
      ? MobileUpdateNotice(controller: widget.controller, child: child)
      : child;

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
    UpdateService.instance.addListener(_updateReady);
    _clock.loadDurations();
    _clock.onEnd = () => announceFocus(context, _clock);
    widget.controller.completionNotice = _completed;
    if (Platform.isAndroid) {
      _widgetChannel.setMethodCallHandler((call) async {
        if (call.method == 'openTask') {
          _queueWidgetTask(call.arguments as String);
        }
      });
      _takeInitialTask();
    }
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
    if (state == AppLifecycleState.resumed) {
      _clock.tick(DateTime.now());
      widget.controller.refreshDay();
      UpdateService.instance.poll();
      widget.controller.syncIfDue();
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) _widgetChannel.setMethodCallHandler(null);
    widget.controller.removeListener(_openPendingTask);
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
                ? tr('已彻底删除 ${targets.length} 条任务',
                    'Permanently deleted ${targets.length} tasks')
                : tr('已将 ${targets.length} 条任务移入垃圾桶',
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
          content: Text(tr('已从垃圾桶恢复 ${targets.length} 条任务',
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

  Widget _buildSidebar({bool inDrawer = false}) => HomeSidebar(
        ctrl: widget.controller,
        clock: _clock,
        inDrawer: inDrawer,
        onNavigate: () {
          if (_isMultiSelectMode) _toggleMultiSelectMode();
        },
        onCollapse: () => setState(() => _sidebarCollapsed = true),
        clearSearch: () {
          _showSearch = false;
          _searchCtrl.clear();
        },
        onSettings: _openSyncSettings,
        onSync: _triggerSync,
      );

  Widget _sortButton() {
    final ctrl = widget.controller;
    return PopupMenuButton<TaskSort>(
      tooltip: tr('排序', 'Sort'),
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

    final listContent = Column(
      children: [
        if (isWide)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
            child: Row(
              children: [
                if (_sidebarCollapsed) ...[
                  IconButton(
                    tooltip: tr('展开侧边栏', 'Open sidebar'),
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
                          SnackBar(
                              content: Text(tr('已将 $n 条已完成任务移入垃圾桶',
                                  'Moved $n completed tasks to Trash'))),
                        );
                      }
                    },
                    icon: const Icon(
                      Icons.delete_sweep,
                      size: 18,
                      color: Colors.redAccent,
                    ),
                    label: Text(
                      tr('一键清空', 'Clear all'),
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  ),
                IconButton(
                  tooltip: tr('搜索任务', 'Search tasks'),
                  icon: const Icon(Icons.search, size: 20),
                  onPressed: () => setState(() => _showSearch = !_showSearch),
                ),
                if (ctrl.activeSmartFilter != SmartFilter.calendar ||
                    ctrl.searchQuery.trim().isNotEmpty)
                  _sortButton(),
                if (!inCalendar)
                  IconButton(
                    tooltip: _isMultiSelectMode
                        ? tr('完成编辑', 'Done')
                        : tr('批量编辑', 'Edit tasks'),
                    icon: Icon(
                      _isMultiSelectMode ? Icons.check : Icons.edit_outlined,
                      size: 20,
                      color: _isMultiSelectMode ? cs.primary : null,
                    ),
                    onPressed: _toggleMultiSelectMode,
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

          // Quick inline add bar (or Trash notice bar)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: Row(
              children: [
                if (inTrash) ...[
                  Expanded(
                    child: Text(
                      tr('垃圾桶中的任务在这里删除后才会彻底清除',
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
                        final n = await ctrl.emptyTrash();
                        if (mounted && n > 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(tr('已彻底清空垃圾桶（$n 条任务）',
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
                        tr('清空垃圾桶', 'Empty Trash'),
                        style: TextStyle(color: Colors.redAccent),
                      ),
                    ),
                ] else ...[
                  Expanded(
                    child: TextField(
                      controller: _quickAddCtrl,
                      decoration: InputDecoration(
                        hintText: tr('添加任务', 'Add a task'),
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
                            tooltip: tr('详细新建任务 (Ctrl+N)', 'New task (Ctrl+N)'),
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
                          tr('这里还没有任务', 'No tasks yet'),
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
                                      ? (d) => showTaskContextMenu(
                                          context,
                                          widget.controller,
                                          task,
                                          d.globalPosition)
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
                  leading: Platform.isAndroid
                      ? Builder(
                          builder: (ctx) => IconButton(
                              tooltip: MaterialLocalizations.of(ctx)
                                  .openAppDrawerTooltip,
                              icon: const UpdateBadge(child: Icon(Icons.menu)),
                              onPressed: () => Scaffold.of(ctx).openDrawer()))
                      : null,
                  title: Text(ctrl.currentSectionTitle),
                  actions: focus
                      ? null
                      : [
                          ListenableBuilder(
                              listenable: ctrl.syncChanges,
                              builder: (_, child) {
                                final last =
                                    ctrl.webDavConfig.lastSyncAt?.toLocal();
                                return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                          ctrl.lastSyncFailed
                                              ? Icons.sync_problem
                                              : Icons.sync,
                                          size: 16),
                                      const SizedBox(width: 4),
                                      Text(
                                          ctrl.isSyncing
                                              ? tr('同步中', 'Syncing')
                                              : last == null
                                                  ? tr('未同步', 'Never synced')
                                                  : DateFormat(
                                                          DateUtils.isSameDay(
                                                                  last,
                                                                  DateTime
                                                                      .now())
                                                              ? 'HH:mm'
                                                              : 'M/d HH:mm')
                                                      .format(last),
                                          style: const TextStyle(fontSize: 11)),
                                      PopupMenuButton<String>(
                                          tooltip: tr('更多操作', 'More actions'),
                                          onSelected: (action) async {
                                            if (action == 'search') {
                                              setState(() =>
                                                  _showSearch = !_showSearch);
                                            }
                                            if (action == 'edit') {
                                              _toggleMultiSelectMode();
                                            }
                                            if (action == 'settings') {
                                              await _openSyncSettings();
                                            }
                                            if (action == 'clear') {
                                              await ctrl.clearCompletedTasks();
                                            }
                                            if (action == 'sort' &&
                                                context.mounted) {
                                              final sort =
                                                  await showModalBottomSheet<
                                                          TaskSort>(
                                                      context: context,
                                                      builder: (ctx) =>
                                                          SafeArea(
                                                              child: Column(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                for (final mode
                                                                    in TaskSort
                                                                        .values)
                                                                  ListTile(
                                                                      title: Text(mode
                                                                          .label),
                                                                      selected:
                                                                          ctrl.taskSort ==
                                                                              mode,
                                                                      onTap: () =>
                                                                          Navigator.pop(
                                                                              ctx,
                                                                              mode))
                                                              ])));
                                              if (sort != null && mounted) {
                                                ctrl.setTaskSort(sort);
                                              }
                                            }
                                          },
                                          itemBuilder: (_) => [
                                                PopupMenuItem(
                                                    value: 'search',
                                                    child: Text(
                                                        tr('搜索', 'Search'))),
                                                if (ctrl.activeSmartFilter !=
                                                        SmartFilter.calendar ||
                                                    ctrl.searchQuery
                                                        .trim()
                                                        .isNotEmpty) ...[
                                                  PopupMenuItem(
                                                      value: 'edit',
                                                      child: Text(
                                                          _isMultiSelectMode
                                                              ? tr('完成编辑',
                                                                  'Done')
                                                              : tr('编辑',
                                                                  'Edit'))),
                                                  PopupMenuItem(
                                                      value: 'sort',
                                                      child: Text(
                                                          tr('排序', 'Sort'))),
                                                ],
                                                PopupMenuItem(
                                                    value: 'settings',
                                                    child: Text(
                                                        tr('设置', 'Settings'))),
                                                if (ctrl.activeSmartFilter ==
                                                        SmartFilter.completed &&
                                                    ctrl.visibleTasks
                                                        .isNotEmpty)
                                                  PopupMenuItem(
                                                      value: 'clear',
                                                      child: Text(tr('一键清空',
                                                          'Clear all'))),
                                              ]),
                                    ]);
                              }),
                        ],
                ),
          body: _withMobileNotice(isWide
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
                                  tr('点击左侧任务查看详情、子任务与图片/文件附件',
                                      'Select a task to see its details, subtasks and files'),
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
