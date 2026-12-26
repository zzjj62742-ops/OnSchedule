import 'package:flutter/material.dart';

import '../language.dart';
import '../models/task_item.dart';
import '../state/app_controller.dart';
import 'add_task_dialog.dart';

class _QuadrantSpec {
  final String roman;
  final String titleZh;
  final String titleEn;
  final TaskPriority priority;
  final Color color;

  const _QuadrantSpec({
    required this.roman,
    required this.titleZh,
    required this.titleEn,
    required this.priority,
    required this.color,
  });

  String get title => tr(titleZh, titleEn);
}

const List<_QuadrantSpec> _kQuadrants = [
  _QuadrantSpec(
    roman: 'I',
    titleZh: '重要且紧急',
    titleEn: 'Urgent & Important',
    priority: TaskPriority.high,
    color: Color(0xFFE55353),
  ),
  _QuadrantSpec(
    roman: 'II',
    titleZh: '重要不紧急',
    titleEn: 'Important',
    priority: TaskPriority.medium,
    color: Color(0xFFF0A500),
  ),
  _QuadrantSpec(
    roman: 'III',
    titleZh: '不重要但紧急',
    titleEn: 'Urgent',
    priority: TaskPriority.low,
    color: Color(0xFF4772FA),
  ),
  _QuadrantSpec(
    roman: 'IV',
    titleZh: '不重要不紧急',
    titleEn: 'Low / Later',
    priority: TaskPriority.none,
    color: Color(0xFF2E9E6B),
  ),
];

class EisenhowerMatrixView extends StatelessWidget {
  final AppController controller;
  final bool wide;
  final ValueChanged<TaskItem> onSelectTask;

  const EisenhowerMatrixView({
    super.key,
    required this.controller,
    required this.onSelectTask,
    this.wide = false,
  });

  Future<void> _quickAdd(BuildContext context, [TaskPriority? priority]) async {
    if (wide) {
      await showDialog<void>(
        context: context,
        builder: (_) => AddTaskDialog(
          controller: controller,
          initialPriority: priority,
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => AddTaskDialog(
          controller: controller,
          sheet: true,
          initialPriority: priority,
        ),
      );
    }
  }

  Future<void> _moveQuadrant(BuildContext context, TaskItem task) async {
    final target = await showModalBottomSheet<TaskPriority>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  tr('移动到象限', 'Move to quadrant'),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ),
            ),
            for (final q in _kQuadrants)
              ListTile(
                leading: CircleAvatar(
                  radius: 12,
                  backgroundColor: q.color,
                  child: Text(
                    q.roman,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                title: Text(q.title),
                trailing: task.priority == q.priority
                    ? const Icon(Icons.check_rounded, size: 18)
                    : null,
                onTap: () => Navigator.of(ctx).pop(q.priority),
              ),
          ],
        ),
      ),
    );
    if (target != null && target != task.priority) {
      await controller.updateTask(task.copyWith(priority: target));
    }
  }

  String _shortDueLabel(DateTime due) {
    final d = due.toLocal();
    return tr('${d.month}月${d.day}日', '${d.month}/${d.day}');
  }

  Widget _buildQuadrantCard(
    BuildContext context,
    _QuadrantSpec spec,
    List<TaskItem> tasks,
    DateTime todayStart,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant.withAlpha(80)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 11,
                  backgroundColor: spec.color,
                  child: Text(
                    spec.roman,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    spec.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: spec.color,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr('添加到${spec.title}', 'Add to ${spec.title}'),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  icon: Icon(
                    Icons.add_rounded,
                    size: 18,
                    color: spec.color.withAlpha(200),
                  ),
                  onPressed: () => _quickAdd(context, spec.priority),
                ),
              ],
            ),
          ),
          Expanded(
            child: tasks.isEmpty
                ? Center(
                    child: Text(
                      tr('没有任务', 'No tasks'),
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    itemCount: tasks.length,
                    itemBuilder: (_, i) {
                      final task = tasks[i];
                      final due = task.dueDate?.toLocal();
                      final isOverdue = due != null &&
                          DateTime(due.year, due.month, due.day)
                              .isBefore(todayStart);
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => onSelectTask(task),
                        onLongPress: () => _moveQuadrant(context, task),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 5,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              GestureDetector(
                                onTap: () => controller.toggleTaskCompleted(task),
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  margin: const EdgeInsets.only(top: 1),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(
                                      color: spec.color.withAlpha(200),
                                      width: 1.6,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      task.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.25,
                                      ),
                                    ),
                                    if (due != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 1),
                                        child: Text(
                                          _shortDueLabel(due),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isOverdue
                                                ? const Color(0xFFE55353)
                                                : const Color(0xFF4772FA),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final active = controller.allTasks
            .where((t) => !t.isDeleted && !t.isTrashed && !t.isCompleted)
            .toList();
        List<TaskItem> forPriority(TaskPriority p) {
          final list = active.where((t) => t.priority == p).toList();
          list.sort((a, b) {
            final ad = a.dueDate;
            final bd = b.dueDate;
            if (ad == null && bd != null) return 1;
            if (ad != null && bd == null) return -1;
            if (ad != null && bd != null && ad != bd) return ad.compareTo(bd);
            return a.title.compareTo(b.title);
          });
          return list;
        }

        return Scaffold(
          backgroundColor: cs.surfaceContainerLow,
          appBar: AppBar(
            backgroundColor: cs.surfaceContainerLow,
            title: Text(tr('四象限', 'Matrix')),
          ),
          floatingActionButton: FloatingActionButton(
            shape: const CircleBorder(),
            backgroundColor: const Color(0xFF4772FA),
            foregroundColor: Colors.white,
            tooltip: tr('添加任务', 'Add task'),
            onPressed: () => _quickAdd(context),
            child: const Icon(Icons.add, size: 30),
          ),
          body: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildQuadrantCard(
                          context,
                          _kQuadrants[0],
                          forPriority(_kQuadrants[0].priority),
                          todayStart,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildQuadrantCard(
                          context,
                          _kQuadrants[1],
                          forPriority(_kQuadrants[1].priority),
                          todayStart,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildQuadrantCard(
                          context,
                          _kQuadrants[2],
                          forPriority(_kQuadrants[2].priority),
                          todayStart,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildQuadrantCard(
                          context,
                          _kQuadrants[3],
                          forPriority(_kQuadrants[3].priority),
                          todayStart,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
