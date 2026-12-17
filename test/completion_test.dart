import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tickflow/models/attachment_item.dart';
import 'package:tickflow/models/subtask_item.dart';
import 'package:tickflow/models/task_item.dart';
import 'package:tickflow/models/task_list.dart';
import 'package:tickflow/services/database_service.dart';
import 'package:tickflow/state/app_controller.dart';
import 'package:tickflow/widgets/task_tile.dart';
import 'package:tickflow/screens/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryDb extends Fake implements DatabaseService {
  @override
  Future<void> undoRepeat(
      TaskItem restored, String nextId, DateTime now) async {
    tasks.remove(nextId);
    tasks[restored.id] = restored;
  }

  final tasks = <String, TaskItem>{};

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

void main() {
  testWidgets('phone and desktop list, order, completion and undo',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final ctrl = AppController(database: _MemoryDb());

    addTearDown(() => tester.view.resetPhysicalSize());
    tester.view.devicePixelRatio = 1;
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.physicalSize = const Size(360, 720);
    await tester.runAsync(ctrl.initialize);
    await ctrl.createTask(title: 'first', priority: TaskPriority.high);
    await ctrl.createTask(title: 'second', dueDate: DateTime(2035));
    expect(ctrl.visibleTasks.first.title, 'first');
    await tester.pumpWidget(MaterialApp(home: HomeScreen(controller: ctrl)));
    await tester.pumpAndSettle();
    expect(find.text('复盘'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    expect(find.byTooltip('排序'), findsOneWidget);
    await tester.tap(find.byTooltip('排序'));
    await tester.pumpAndSettle();
    expect(find.text('按分类'), findsOneWidget);
    expect(find.text('按重要程度'), findsOneWidget);
    await tester.tap(find.text('按截止日期'));
    await tester.pumpAndSettle();
    expect(ctrl.visibleTasks.first.title, 'second');
    await tester.tap(find.byTooltip('标记为已完成').first);
    await tester.pumpAndSettle();
    expect(ctrl.visibleTasks.length, 1);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(ctrl.visibleTasks.length, 2);
    tester.view.physicalSize = const Size(1240, 800);
    await tester.pumpAndSettle();
    expect(find.text('复盘'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.drag_indicator), findsNothing);
    expect(find.byTooltip('排序'), findsOneWidget);
    expect(find.text('智能清单'), findsOneWidget);
    expect(find.text('月历'), findsOneWidget);
    await tester.tap(find.text('月历'));
    await tester.pumpAndSettle();
    expect(ctrl.currentSectionTitle, '月历');
    expect(ctrl.activeSmartFilter, SmartFilter.calendar);
    expect(find.text('我的清单'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    ctrl.dispose();
  });
  testWidgets('sorts by list, keeping pinned tasks first', (tester) async {
    final ctrl = AppController(database: _MemoryDb());
    final now = DateTime.now();
    ctrl.lists.addAll([
      for (final id in ['z', 'a'])
        TaskList(id: id, name: id, colorValue: 0, sortOrder: 0, updatedAt: now)
    ]);
    for (final id in ['a', 'z', 'pin']) {
      ctrl.allTasks.add(TaskItem(
          id: id,
          title: id,
          listId: id == 'pin' ? 'a' : id,
          createdAt: now,
          updatedAt: now,
          isPinned: id == 'pin'));
    }
    ctrl.setTaskSort(TaskSort.category);
    expect(ctrl.visibleTasks.map((t) => t.id), ['pin', 'z', 'a']);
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
}
