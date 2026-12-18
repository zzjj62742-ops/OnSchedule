import 'package:flutter/material.dart';
import '../state/app_controller.dart';
import '../models/task_item.dart';

Future<void> showTaskContextMenu(
  BuildContext context,
  AppController ctrl,
  TaskItem task,
  Offset globalPosition,
) async {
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

  if (action == null || !context.mounted) return;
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
