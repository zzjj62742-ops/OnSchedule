import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tickflow/models/attachment_item.dart';
import 'package:tickflow/models/subtask_item.dart';
import 'package:tickflow/models/task_item.dart';
import 'package:tickflow/models/task_list.dart';
import 'package:tickflow/services/database_service.dart';
import 'package:tickflow/state/app_controller.dart';
import 'package:tickflow/widgets/task_tile.dart';

class _MemoryDb extends Fake implements DatabaseService {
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
    await tester.pump(const Duration(milliseconds: 60));
    expect(title, findsNothing);
    expect(ctrl.visibleTasks.single.isCompleted, isFalse);
    await ctrl.toggleTaskCompleted(db.tasks['a']!);
    await tester.pump();
    expect(title, findsOneWidget);
    expect(dings, 1);
  });
}
