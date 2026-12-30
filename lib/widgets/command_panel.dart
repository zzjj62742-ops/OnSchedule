import 'package:flutter/material.dart';
import '../language.dart';
import '../state/app_controller.dart';
import 'add_task_dialog.dart';

Future<void> commandPanel(BuildContext context, AppController ctrl,
    ValueChanged<String> open, VoidCallback reset) async {
  var query = '';
  final action = await showDialog<VoidCallback>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        final results = <({
          String label,
          String category,
          IconData icon,
          VoidCallback run,
        })>[];
        void add(
          String label,
          String category,
          IconData icon,
          VoidCallback run, [
          String detail = '',
        ]) {
          if ('$label $detail $category'.toLowerCase().contains(query)) {
            results.add((
              label: label,
              category: category,
              icon: icon,
              run: run,
            ));
          }
        }

        add(
          tr('新建任务', 'New task'),
          tr('命令', 'Cmd'),
          Icons.add,
          () => showDialog<void>(
            context: context,
            builder: (_) => AddTaskDialog(controller: ctrl),
          ),
        );
        for (final v in SmartFilter.values) {
          final label = switch (v) {
            SmartFilter.all => tr('全部任务', 'All tasks'),
            SmartFilter.overdue => tr('逾期', 'Overdue'),
            SmartFilter.today => tr('今日', 'Today'),
            SmartFilter.next7Days => tr('未来 7 天', 'Next 7 days'),
            SmartFilter.calendar => tr('日历', 'Calendar'),
            SmartFilter.courses => tr('课表', 'Classes'),
            SmartFilter.focus => tr('专注', 'Focus'),
            SmartFilter.matrix => tr('四象限', 'Matrix'),
            SmartFilter.countdown => tr('倒数纪念日', 'Countdowns'),
            SmartFilter.habits => tr('习惯打卡', 'Habits'),
            SmartFilter.notes => tr('随笔', 'Notes'),
            SmartFilter.completed => tr('已完成', 'Completed'),
            SmartFilter.trash => tr('回收站', 'Trash'),
          };
          add(
            label,
            tr('视图', 'View'),
            Icons.space_dashboard_outlined,
            () => ctrl.selectSmartFilter(v),
          );
        }
        for (final l in ctrl.lists) {
          add(
            l.displayName,
            tr('清单', 'List'),
            Icons.tag,
            () => ctrl.selectList(l.id),
          );
        }
        for (final t
            in ctrl.allTasks.where((t) => !t.isTrashed && !t.isDeleted)) {
          add(
            t.title,
            tr('任务', 'Task'),
            t.isCompleted
                ? Icons.check_circle_outline
                : Icons.radio_button_unchecked,
            () {
              ctrl.selectSmartFilter(
                t.isCompleted ? SmartFilter.completed : SmartFilter.all,
              );
              open(t.id);
            },
            t.notes,
          );
        }
        for (final c in ctrl.countdowns) {
          add(
            '${c.emoji} ${c.title}',
            tr('倒数日', 'Countdown'),
            Icons.event_available_outlined,
            () => ctrl.selectSmartFilter(SmartFilter.countdown),
            c.notes,
          );
        }
        for (final course in ctrl.courses.where((c) => !c.isDeleted)) {
          add(
            course.name,
            tr('课表', 'Course'),
            Icons.school_outlined,
            () => ctrl.selectSmartFilter(SmartFilter.courses),
            '${course.teacher} ${course.location}',
          );
        }
        for (final h in ctrl.activeHabits) {
          add(
            '${h.emoji} ${h.title}',
            tr('习惯', 'Habit'),
            Icons.track_changes_rounded,
            () => ctrl.selectSmartFilter(SmartFilter.habits),
          );
        }
        for (final n in ctrl.activeNotes) {
          add(
            n.title.trim().isNotEmpty ? n.title.trim() : n.content.trim(),
            tr('随笔', 'Note'),
            Icons.sticky_note_2_outlined,
            () => ctrl.selectSmartFilter(SmartFilter.notes),
            n.content,
          );
        }

        final cs = Theme.of(ctx).colorScheme;
        return Dialog(
          alignment: const Alignment(0, -.45),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: tr(
                      '全局搜索任务、清单、倒数日、课表、习惯…',
                      'Search tasks, lists, countdowns, courses, habits…',
                    ),
                    border: InputBorder.none,
                  ),
                  onChanged: (s) =>
                      refresh(() => query = s.trim().toLowerCase()),
                  onSubmitted: (_) {
                    if (results.isNotEmpty) {
                      Navigator.pop(ctx, results.first.run);
                    }
                  },
                ),
                const Divider(height: 1),
                if (results.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(tr('没有匹配结果', 'No matches')),
                  ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: results.length,
                    itemBuilder: (_, i) {
                      final r = results[i];
                      return ListTile(
                        dense: true,
                        leading: Icon(r.icon, size: 19),
                        title: Text(
                          r.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                r.category,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (i == 0) ...[
                              const SizedBox(width: 6),
                              const Icon(Icons.keyboard_return, size: 15),
                            ],
                          ],
                        ),
                        onTap: () => Navigator.pop(ctx, r.run),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (action != null && context.mounted) {
    reset();
    action();
  }
}
