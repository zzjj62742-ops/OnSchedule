import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../language.dart';
import '../state/app_controller.dart';
import 'focus_timer.dart';

class FloatingFocusBar extends StatelessWidget {
  final FocusClock clock;
  final AppController controller;
  final VoidCallback onRestore;

  const FloatingFocusBar({
    super.key,
    required this.clock,
    required this.controller,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: clock,
      builder: (ctx, _) {
        final task = clock.taskId == null
            ? null
            : controller.allTasks
                .where((t) => t.id == clock.taskId && !t.isDeleted)
                .firstOrNull;
        final title = task?.title ?? clock.title;
        return Material(
          color: cs.surfaceContainerLowest,
          child: DragToMoveArea(
            child: Container(
              height: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                border: Border.all(
                  color: cs.primary.withValues(alpha: 0.35),
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    clock.inBreak ? Icons.coffee_rounded : Icons.timer_outlined,
                    size: 18,
                    color: clock.inBreak ? cs.tertiary : cs.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    clock.label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: clock.inBreak ? cs.tertiary : cs.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: clock.running
                        ? tr('暂停', 'Pause')
                        : tr('继续', 'Resume'),
                    icon: Icon(
                      clock.running
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 20,
                    ),
                    onPressed: clock.toggle,
                  ),
                  if (task != null && !task.isCompleted)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: tr('完成任务', 'Complete task'),
                      icon: const Icon(Icons.check_circle_outline, size: 19),
                      onPressed: () => controller.toggleTaskCompleted(task),
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: tr('展开主窗口', 'Restore window'),
                    icon: const Icon(Icons.open_in_full_rounded, size: 17),
                    onPressed: onRestore,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
