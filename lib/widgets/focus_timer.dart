import 'dart:async';
import 'package:flutter/material.dart';
import '../models/task_item.dart';
import '../services/reminder_service.dart';
import '../state/app_controller.dart';

class FocusClock extends ChangeNotifier {
  bool rest = false;
  DateTime? deadline;
  Duration left = const Duration(minutes: 25);
  Timer? _timer;
  String? taskId;
  String title = '自由专注';
  VoidCallback? onEnd;
  String get label {
    final seconds = (left.inMilliseconds + 999) ~/ 1000;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  void tick(DateTime now) {
    if (deadline == null) return;
    left = deadline!.difference(now);
    if (left <= Duration.zero) {
      reset(!rest);
      onEnd?.call();
    } else {
      notifyListeners();
    }
  }

  void toggle() {
    if (deadline == null) {
      deadline = DateTime.now().add(left);
      _timer = Timer.periodic(
          const Duration(seconds: 1), (_) => tick(DateTime.now()));
    } else {
      tick(DateTime.now());
      _timer?.cancel();
      deadline = null;
    }
    unawaited(ReminderService.instance
        .scheduleFocus(deadline, rest ? '休息结束' : '$title · 专注结束'));
    notifyListeners();
  }

  void reset(bool toRest) {
    _timer?.cancel();
    unawaited(ReminderService.instance.scheduleFocus(null, ''));
    rest = toRest;
    deadline = null;
    left = Duration(minutes: rest ? 5 : 25);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class FocusButton extends StatelessWidget {
  const FocusButton(this.clock, this.controller, {super.key});
  final FocusClock clock;
  final AppController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: clock,
      builder: (context, _) => IconButton(
            tooltip: '番茄钟 · ${clock.label}',
            onPressed: () => open(context),
            icon: clock.deadline == null
                ? const Icon(Icons.timer_outlined, size: 21)
                : Text(clock.label,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.primary)),
          ));

  void open(BuildContext context) {
    final tasks = controller.allTasks
        .where((t) => !t.isCompleted && !t.isTrashed && !t.isDeleted)
        .toList();
    if (clock.deadline == null &&
        !clock.rest &&
        clock.left == const Duration(minutes: 25)) {
      final current =
          tasks.where((t) => t.id == controller.selectedTaskId).firstOrNull;
      if (current != null) {
        clock.taskId = current.id;
        clock.title = current.title;
      }
    }
    showDialog<void>(
        context: context,
        builder: (ctx) => ListenableBuilder(
            listenable: clock,
            builder: (context, _) {
              final running = clock.deadline != null;
              return AlertDialog(
                  title: Text(clock.rest ? '短休息' : '番茄专注'),
                  content: SizedBox(
                      width: 290,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        DropdownButton<String>(
                            isExpanded: true,
                            value: tasks.any((t) => t.id == clock.taskId)
                                ? clock.taskId
                                : '',
                            items: [
                              const DropdownMenuItem(
                                  value: '', child: Text('自由专注')),
                              for (final TaskItem t in tasks)
                                DropdownMenuItem(
                                    value: t.id,
                                    child: Text(t.title,
                                        overflow: TextOverflow.ellipsis))
                            ],
                            onChanged: running
                                ? null
                                : (id) {
                                    clock.taskId = id;
                                    clock.title = tasks
                                            .where((t) => t.id == id)
                                            .firstOrNull
                                            ?.title ??
                                        '自由专注';
                                    clock.reset(clock.rest);
                                  }),
                        const SizedBox(height: 20),
                        Text(clock.label,
                            style: Theme.of(context).textTheme.displayMedium),
                        const SizedBox(height: 16),
                        LinearProgressIndicator(
                            value: (clock.left.inMilliseconds /
                                    (clock.rest ? 300000 : 1500000))
                                .clamp(0, 1)),
                        const SizedBox(height: 16),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                  tooltip: '重置',
                                  onPressed: () => clock.reset(clock.rest),
                                  icon: const Icon(Icons.refresh)),
                              FilledButton(
                                  onPressed: clock.toggle,
                                  child: Text(running ? '暂停' : '开始')),
                              IconButton(
                                  tooltip: clock.rest ? '切换到专注' : '切换到休息',
                                  onPressed: () => clock.reset(!clock.rest),
                                  icon: const Icon(Icons.skip_next))
                            ])
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('收起'))
                  ]);
            }));
  }
}

void announceFocus(BuildContext context, FocusClock clock) {
  final text = clock.rest ? '专注结束，休息一下吧' : '休息结束，可以继续专注了';
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('${clock.title} · $text')));
  unawaited(ReminderService.instance.showWindowsToast(text, clock.title));
}
