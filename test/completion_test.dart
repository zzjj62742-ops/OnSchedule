import 'package:flutter/services.dart';
import 'package:onschedule/widgets/task_detail_panel.dart';
import 'package:onschedule/services/update_service.dart';
import 'package:onschedule/language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/models/attachment_item.dart';
import 'package:onschedule/models/course_item.dart';
import 'package:onschedule/models/subtask_item.dart';
import 'package:onschedule/models/task_item.dart';
import 'package:onschedule/models/task_list.dart';
import 'package:onschedule/services/database_service.dart';
import 'package:onschedule/state/app_controller.dart';
import 'package:onschedule/widgets/task_tile.dart';
import 'package:onschedule/screens/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryDb extends Fake implements DatabaseService {
  @override
  Future<void> undoRepeat(
      TaskItem restored, String nextId, DateTime now) async {
    tasks.remove(nextId);
    tasks[restored.id] = restored;
  }

  @override
  Future<void> applySyncedData(
      {SyncSnapshot? expected,
      Map<String, Set<String>> retiredRows = const {},
      required List<TaskList> lists,
      required List<TaskItem> tasks,
      required List<SubtaskItem> subtasks,
      required List<AttachmentItem> attachments}) async {
    for (final list in lists) {
      await upsertList(list);
    }
    for (final task in tasks) {
      await upsertTask(task);
    }
    for (final sub in subtasks) {
      await upsertSubtask(sub);
    }
    for (final file in attachments) {
      await upsertAttachment(file);
    }
  }

  @override
  Future<TaskItem?> patchText(String id, String? title, String? notes) async {
    final task = tasks[id]!;
    return tasks[id] =
        task.copyWith(title: title ?? task.title, notes: notes ?? task.notes);
  }

  final tasks = <String, TaskItem>{};
  final courses = <String, CourseItem>{};

  @override
  Future<List<CourseItem>> getAllCourses({bool includeDeleted = false}) async =>
      courses.values.where((c) => includeDeleted || !c.isDeleted).toList();

  @override
  Future<void> upsertCourse(CourseItem course) async =>
      courses[course.id] = course;

  @override
  Future<void> upsertCourses(List<CourseItem> items) async {
    for (final c in items) {
      courses[c.id] = c;
    }
  }

  @override
  Future<void> markAllCoursesDeleted(DateTime nowUtc) async {
    for (final id in courses.keys.toList()) {
      courses[id] = courses[id]!.copyWith(isDeleted: true, updatedAt: nowUtc);
    }
  }

  @override
  Future<void> upsertTask(TaskItem task) async => tasks[task.id] = task;

  @override
  Future<List<TaskItem>> getAllTasks({bool includeDeleted = false}) async =>
      tasks.values.toList();

  @override
  Future<List<TaskList>> getAllLists({bool includeDeleted = false}) async => [];

  @override
  Future<List<SubtaskItem>> getAllSubtasks(
          {bool includeDeleted = false}) async =>
      [];

  @override
  Future<List<AttachmentItem>> getAllAttachments(
          {bool includeDeleted = false}) async =>
      [];
}

class _ListDb extends _MemoryDb {
  TaskList? saved;
  final deleted = <String>{};
  @override
  Future<void> upsertList(TaskList list) async {
    saved = list;
    if (list.isDeleted) deleted.add(list.id);
  }

  @override
  Future<List<TaskList>> getAllLists({bool includeDeleted = false}) async => [
        for (final name in ['inbox', '工作', '学习'])
          if (!deleted.contains(name))
            TaskList(
                id: name,
                name: name,
                colorValue: 0xff4772fa,
                sortOrder: 0,
                updatedAt: DateTime.now())
      ];
}

void main() {
  test('completed history survives trash cleanup without double counting',
      () async {
    SharedPreferences.setMockInitialValues({
      'completedArchive': <String>['a', 'b']
    });
    final db = _ListDb();
    final now = DateTime.now();
    db.tasks['a'] = TaskItem(
        id: 'a',
        title: 'done',
        listId: 'inbox',
        createdAt: now,
        updatedAt: now,
        isCompleted: true);
    final ctrl = AppController(database: db);
    await ctrl.initialize();
    expect(ctrl.completedCount, 2);
    await ctrl.toggleTaskCompleted(ctrl.allTasks.single);
    expect(ctrl.completedCount, 1);
    ctrl.dispose();
  });
  testWidgets('today view stays pure on phone, adds twice and opens commands',
      (tester) async {
    for (final suffix in ['', '_event']) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel('dev.leanflutter.plugins/hotkey_manager$suffix'),
          (call) async => null);
    }
    SharedPreferences.setMockInitialValues({});
    final db = _ListDb();
    final ctrl = AppController(database: db);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(ctrl.initialize);
    await ctrl.createTask(title: '未排期');
    await ctrl.createTask(
        title: '昨日任务',
        dueDate: DateTime.now().subtract(const Duration(days: 1)));
    await ctrl.createTask(title: '今日任务', dueDate: DateTime.now());
    await tester.pumpWidget(MaterialApp(home: HomeScreen(controller: ctrl)));
    await tester.pumpAndSettle();
    expect(find.text('今晚'), findsNothing);
    expect(find.text('今日进度'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('今日任务'), findsOneWidget);
    expect(find.text('未排期'), findsNothing);
    expect(find.text('昨日任务'), findsNothing);
    expect(find.text('无日期'), findsNothing);
    expect(find.text('未来 7 天'), findsNothing);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '手机记录');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(ctrl.allTasks.first.title, '手机记录');
    tester.view.physicalSize = const Size(1220, 850);
    await tester.pumpAndSettle();
    final field = find.byType(TextField).first;
    await tester.enterText(field, '明天9点 会议 !1 #工作');
    await tester.pumpAndSettle();
    expect(find.byType(InputChip), findsNWidgets(4));
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(ctrl.allTasks.first.dueDate, isNull);
    expect(ctrl.allTasks.first.listId, '工作');
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(field, '复习');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(ctrl.allTasks.first.title, '复习');
    tester.view.physicalSize = const Size(1220, 850);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.enterText(
        find.descendant(
            of: find.byType(Dialog), matching: find.byType(TextField)),
        '未排期');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(ctrl.selectedTask?.title, '未排期');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    ctrl.dispose();
  });
  testWidgets('quick switch, exit and disposal preserve edits by task',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = _ListDb();
    final ctrl = AppController(database: db);
    addTearDown(ctrl.dispose);
    await tester.runAsync(ctrl.initialize);
    final a = await ctrl.createTask(title: 'A');
    final b = await ctrl.createTask(title: 'B');
    Future<void> show(TaskItem task) => tester.pumpWidget(MaterialApp(
        home: Scaffold(body: TaskDetailPanel(controller: ctrl, task: task))));
    final fields = find.byType(TextField);
    await show(a);
    await tester.enterText(fields.at(2), 'draft A');
    await tester.enterText(fields.at(1), 'notes A');
    await show(b);
    await tester.pump();
    expect(find.text('draft A'), findsNothing);
    expect(db.tasks[a.id]!.notes, 'notes A');
    await tester.enterText(fields.at(1), 'notes B');
    expect(await ctrl.flushEdits(), isTrue);
    expect(db.tasks[b.id]!.notes, 'notes B');
    await show(db.tasks[a.id]!);
    expect(find.text('draft A'), findsOneWidget);
    await tester.enterText(fields.first, 'renamed A');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(db.tasks[a.id]!.title, 'renamed A');
    expect(db.tasks[b.id]!.title, 'B');
    expect(ctrl.editFlushers, isEmpty);
  });
  testWidgets(
      'list removal migrates or trashes tasks without permanent deletion',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = _ListDb();
    final ctrl = AppController(database: db);
    addTearDown(ctrl.dispose);
    await tester.runAsync(ctrl.initialize);
    final task = await ctrl.createTask(title: 'draft', listId: '工作');
    await ctrl.deleteList('工作', destination: '学习');
    expect(db.tasks[task.id]!.listId, '学习');
    expect(db.tasks[task.id]!.isTrashed, isFalse);
    await ctrl.deleteList('学习', trash: true);
    expect(db.tasks[task.id]!.isTrashed, isTrue);
    expect(db.tasks[task.id]!.isDeleted, isFalse);
    expect(db.tasks[task.id]!.listId, TaskList.inboxId);
    expect(ctrl.lists.single.id, TaskList.inboxId);
    await tester.pump(const Duration(seconds: 1));
  });
  testWidgets('inline rename and selected list deletion default to Inbox',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = _ListDb();
    final ctrl = AppController(database: db);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1240, 800);
    await tester.runAsync(ctrl.initialize);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(controller: ctrl)));
    await tester.pumpAndSettle();
    expect(find.text('支持我们'), findsNothing);
    final updates = UpdateService.instance;
    updates.ready = UpdateAsset('9.0.0', '', Uri(), 10);
    addTearDown(() => updates.ready = null);
    // ignore: invalid_use_of_protected_member
    updates.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('新版本 9.0.0'), findsNothing);
    expect(find.byIcon(Icons.keyboard_command_key), findsNothing);
    Color? railColor(String label) => tester
        .widget<IconButton>(find
            .byWidgetPredicate((w) => w is IconButton && w.tooltip == label))
        .style
        ?.backgroundColor
        ?.resolve({});
    expect(railColor('收起侧栏'), isNot(railColor('任务')));
    expect(railColor('任务'), isNot(Colors.transparent));
    final toggle = tester.getCenter(find.byTooltip('收起侧栏'));
    final tasks = tester.getCenter(find.byTooltip('任务'));
    final settings = find.byTooltip('设置');
    expect(settings, findsOneWidget);
    final gear = tester.getCenter(settings);
    expect(gear.dx, tasks.dx);
    expect(gear.dy, greaterThan(730));
    expect(toggle.dx, greaterThan(tasks.dx));
    await tester.tap(find.byTooltip('收起侧栏'));
    await tester.pumpAndSettle();
    expect(find.text('默认清单'), findsNothing);
    for (final tab in ['任务', '视图', '任务', '番茄钟', '任务']) {
      await tester.tap(find.byTooltip(tab));
      await tester.pumpAndSettle();
      expect(find.byTooltip('展开侧边栏'), findsOneWidget);
      expect(tester.getCenter(settings), gear);
      expect(find.text('默认清单'), findsNothing);
    }
    expect(tester.getCenter(find.byTooltip('展开侧边栏')).dx, lessThan(toggle.dx));
    await tester.tap(find.byTooltip('展开侧边栏'));
    await tester.pumpAndSettle();
    updates.ready = null;
    // ignore: invalid_use_of_protected_member
    updates.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('新版本 9.0.0'), findsNothing);
    expect(find.byTooltip('云同步'), findsOneWidget);
    expect(find.text('默认清单'), findsOneWidget);
    expect(tester.getCenter(settings), gear);
    expect(tester.getCenter(find.byTooltip('新建清单')).dx,
        tester.getCenter(find.byTooltip('搜索')).dx);
    await tester.longPress(find.text('学习'));
    await tester.pumpAndSettle();
    double menuY(String name) => tester.getCenter(find.text(name)).dy;
    expect(menuY('重命名'), lessThan(menuY('样式')));
    expect(menuY('样式'), lessThan(menuY('删除')));
    await tester.tap(find.text('样式'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byTooltip('默认颜色'), findsOneWidget);
    await tester.tapAt(const Offset(25, 25));
    await tester.pumpAndSettle();
    expect(find.byTooltip('默认颜色'), findsNothing);

    await tester.longPress(find.text('学习'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('样式'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('颜色 2'));
    await tester.pumpAndSettle();
    expect(db.saved?.colorValue, 0xfff58b36);
    expect(db.saved?.name, '学习');

    await tester.tap(find.byTooltip('新建清单'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '新清单');
    await tester.tap(find.byTooltip('选择颜色'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('颜色 2'));
    await tester.pumpAndSettle();
    expect(find.text('新清单'), findsOneWidget);
    expect(find.byTooltip('颜色 2'), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('学习'));
    await tester.pumpAndSettle();
    expect(find.text('重命名'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await tester.pumpWidget(const SizedBox());
    ctrl.dispose();
  });

  testWidgets(
      'today shows only tasks due on today local date while overdue and all stay distinct',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController(database: _MemoryDb());
    addTearDown(ctrl.dispose);
    await tester.runAsync(ctrl.initialize);
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    await ctrl.createTask(
        title: 'past', dueDate: day.subtract(const Duration(seconds: 1)));
    await ctrl.createTask(title: 'start', dueDate: day);
    await ctrl.createTask(
        title: 'last',
        dueDate: tomorrow.subtract(const Duration(milliseconds: 1)));
    await ctrl.createTask(title: 'future', dueDate: tomorrow);
    await ctrl.createTask(title: 'undated');
    expect(ctrl.activeSmartFilter, SmartFilter.today);
    expect(ctrl.visibleTasks.map((t) => t.title),
        unorderedEquals(['start', 'last']));
    expect(ctrl.countForSmartFilter(SmartFilter.today), 2);
    expect(ctrl.countForSmartFilter(SmartFilter.overdue), greaterThanOrEqualTo(1));
    ctrl.selectSmartFilter(SmartFilter.overdue);
    expect(ctrl.visibleTasks.map((t) => t.title), contains('past'));
    ctrl.selectSmartFilter(SmartFilter.all);
    expect(ctrl.visibleTasks.length, 5);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('English sidebar and calendar fit the desktop', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await language.select('en');
    addTearDown(() => language.select('zh'));
    final ctrl = AppController(database: _MemoryDb());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1240, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.runAsync(ctrl.initialize);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(controller: ctrl)));
    await tester.pumpAndSettle();
    expect(ctrl.currentSectionTitle, 'Today');
    await ctrl.createTask(title: 'Weekly review', dueDate: DateTime.now());
    await tester.tap(find.byTooltip('Calendar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Next week'), findsOneWidget);
    expect(find.text('Weekly review'), findsOneWidget);
    tester.view.physicalSize = const Size(390, 800);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Next week'), findsOneWidget);
    expect(find.text('Weekly review'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    ctrl.dispose();
  });

  testWidgets('phone and desktop list, order, completion and undo',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController(database: _MemoryDb());

    addTearDown(() => tester.view.resetPhysicalSize());
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(360, 720);
    await tester.runAsync(ctrl.initialize);
    ctrl.selectSmartFilter(SmartFilter.all);
    await ctrl.createTask(title: 'first', priority: TaskPriority.high);
    await ctrl.createTask(title: 'second', dueDate: DateTime(2035));
    expect(ctrl.visibleTasks.first.title, 'first');
    await tester.pumpWidget(MaterialApp(home: HomeScreen(controller: ctrl)));
    await tester.pumpAndSettle();
    expect(find.text('复盘'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(find.text('任务设置'), findsOneWidget);
    expect(find.text('搜索'), findsNothing);
    expect(find.text('编辑'), findsOneWidget);
    await tester.tap(find.text('排序'));
    await tester.pumpAndSettle();
    expect(find.text('智能排序'), findsOneWidget);
    expect(find.text('按分类'), findsNothing);
    expect(find.text('优先级别'), findsOneWidget);
    await tester.tap(find.text('截止时间'));
    await tester.pumpAndSettle();
    expect(ctrl.visibleTasks.first.title, 'second');
    await tester.tap(find.byTooltip('标记为已完成').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(ctrl.visibleTasks.length, 1);
    await tester.tap(find.text('撤销'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(ctrl.visibleTasks.length, 2);
    tester.view.physicalSize = const Size(1240, 800);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('复盘'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    expect(find.byTooltip('更多操作'), findsOneWidget);
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (final label in ['编辑', '排序']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('排序'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('智能排序'), findsOneWidget);
    await tester.tap(find.text('截止时间'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('智能清单'), findsNothing);
    expect(find.text('今天'), findsOneWidget);
    expect(find.byTooltip('视图'), findsOneWidget);
    await tester.tap(find.byTooltip('视图'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(ctrl.currentSectionTitle, '视图');
    expect(ctrl.activeSmartFilter, SmartFilter.calendar);
    await tester.tap(find.text('周历视图'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('下一周'), findsOneWidget);
    await tester.tap(find.byTooltip('下一周'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('月历视图'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('下个月'), findsOneWidget);
    await tester.tap(find.byTooltip('任务'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('全部任务'), findsWidgets);
    expect(find.text('逾期'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    ctrl.dispose();
  });
  testWidgets('smart sort prioritizes urgent work and respects pins',
      (tester) async {
    final ctrl = AppController(database: _MemoryDb());
    ctrl.selectSmartFilter(SmartFilter.all);
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    void add(String id, {DateTime? due, bool high = false}) {
      ctrl.allTasks.add(TaskItem(
          id: id,
          title: id,
          listId: 'inbox',
          createdAt: now,
          updatedAt: now,
          dueDate: due,
          isPinned: id == 'pin',
          priority: high ? TaskPriority.high : TaskPriority.none));
    }

    add('normal');
    add('future', due: tomorrow);
    add('high', high: true);
    add('today', due: tomorrow.subtract(const Duration(microseconds: 1)));
    add('late', due: now.subtract(const Duration(hours: 1)));
    add('pin');
    expect(ctrl.taskSort, TaskSort.smart);
    expect(ctrl.visibleTasks.map((t) => t.id),
        ['pin', 'late', 'today', 'high', 'future', 'normal']);
    ctrl.setTaskSort(TaskSort.priority);
    expect(ctrl.visibleTasks[1].id, 'high');
    ctrl.setTaskSort(TaskSort.date);
    expect(ctrl.visibleTasks[1].id, 'late');
    ctrl.dispose();
  });
  testWidgets(
      'completed view sorts tasks in reverse chronological order by completedAt',
      (tester) async {
    final ctrl = AppController(database: _MemoryDb());
    ctrl.selectSmartFilter(SmartFilter.completed);
    final base = DateTime.utc(2026, 12, 30, 12);
    ctrl.allTasks.addAll([
      TaskItem(
        id: 'oldest_pinned',
        title: 'oldest',
        listId: 'inbox',
        isCompleted: true,
        isPinned: true,
        dueDate: base.subtract(const Duration(days: 5)),
        completedAt: base,
        createdAt: base,
        updatedAt: base,
      ),
      TaskItem(
        id: 'middle_fallback',
        title: 'middle',
        listId: 'inbox',
        isCompleted: true,
        createdAt: base,
        updatedAt: base.add(const Duration(hours: 2)),
      ),
      TaskItem(
        id: 'newest',
        title: 'newest',
        listId: 'inbox',
        isCompleted: true,
        dueDate: base.add(const Duration(days: 5)),
        completedAt: base.add(const Duration(hours: 4)),
        createdAt: base,
        updatedAt: base.add(const Duration(hours: 4)),
      ),
    ]);
    for (final s in TaskSort.values) {
      ctrl.setTaskSort(s);
      expect(
        ctrl.visibleTasks.map((t) => t.id).toList(),
        ['newest', 'middle_fallback', 'oldest_pinned'],
      );
    }
    ctrl.dispose();
  });
  testWidgets('undo restores the repeat and removes its next occurrence',
      (tester) async {
    final db = _MemoryDb();
    var finishes = 0;
    final ctrl = AppController(database: db, onFinish: () => finishes++);
    addTearDown(ctrl.dispose);
    late Future<bool> Function() undo;
    ctrl.completionNotice = (finish, action) {
      undo = action;
    };
    final task = await ctrl.createTask(
        title: 'repeat', dueDate: DateTime.now(), repeatRule: RepeatRule.daily);
    await ctrl.toggleTaskCompleted(task);
    expect(finishes, 1);
    expect(db.tasks.length, 2);
    expect(await undo(), isTrue);
    expect(ctrl.visibleTasks.single.repeatRule, RepeatRule.daily);
    expect(ctrl.visibleTasks.single.isCompleted, isFalse);
    expect(db.tasks.length, 1);
    await tester.pump(const Duration(seconds: 1));
  });
  testWidgets('checks immediately, saves once, then leaves the list',
      (tester) async {
    final db = _MemoryDb();
    var dings = 0;
    final ctrl = AppController(database: db, onCompleted: () => dings++);
    ctrl.selectSmartFilter(SmartFilter.all);
    addTearDown(ctrl.dispose);
    final now = DateTime.now().toUtc();
    final task = TaskItem(
      id: 'a',
      title: 'Read',
      listId: 'inbox',
      createdAt: now,
      updatedAt: now,
      dueDate: now,
      repeatRule: RepeatRule.daily,
    );
    await ctrl.updateTask(task);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: ctrl,
          builder: (_, __) => Column(children: [
            for (final t in ctrl.visibleTasks)
              TaskTile(
                key: ValueKey(t.id),
                task: t,
                isCompleting: ctrl.isCompleting(t.id),
                list: null,
                subtaskCount: 0,
                completedSubtaskCount: 0,
                attachmentCount: 0,
                isSelected: false,
                onTap: () {},
                onToggle: () => ctrl.toggleTaskCompleted(t),
              ),
          ]),
        ),
      ),
    ));
    await tester.tap(find.byTooltip('标记为已完成'));
    await tester.pump();
    await ctrl.toggleTaskCompleted(task);
    expect(dings, 1);
    expect(db.tasks.length, 2);
    expect(db.tasks['a']!.isCompleted, isTrue);
    expect(find.byIcon(Icons.check), findsOneWidget);
    final title = find.descendant(
        of: find.byKey(const ValueKey('a')), matching: find.text('Read'));
    expect(tester.widget<Text>(title).style!.decoration,
        TextDecoration.lineThrough);
    await tester.pump(const Duration(milliseconds: 500));
    expect(title, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 310));
    expect(title, findsNothing);
    expect(ctrl.visibleTasks.single.isCompleted, isFalse);
    await ctrl.toggleTaskCompleted(db.tasks['a']!);
    await tester.pump();
    expect(title, findsOneWidget);
    expect(dings, 1);
  });

  testWidgets('multi-select mode toggles single item via Checkbox',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController(database: _MemoryDb());
    await tester.runAsync(ctrl.initialize);
    ctrl.selectSmartFilter(SmartFilter.all);
    await ctrl.createTask(title: 'alpha');
    await ctrl.createTask(title: 'beta');

    await tester.pumpWidget(MaterialApp(home: HomeScreen(controller: ctrl)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    expect(find.text('已选 0 项'), findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(2));

    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('已选 1 项'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, isTrue);

    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('已选 0 项'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    ctrl.dispose();
  });
}
