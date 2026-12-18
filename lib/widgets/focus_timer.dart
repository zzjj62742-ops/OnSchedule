import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'focus_glass.dart';
import 'package:flutter/material.dart';
import '../models/task_item.dart';
import '../services/reminder_service.dart';
import '../state/app_controller.dart';

class FocusClock extends ChangeNotifier {
  bool _disposed = false;
  bool _picked = false;
  Duration duration = const Duration(minutes: 25);
  bool get running => deadline != null;
  bool turning = false;
  int turns = 0;
  Timer? _turn;
  bool get started => turning || running || left != duration;
  void begin() {
    if (started) return;
    turning = true;
    turns++;
    notifyListeners();
    _turn = Timer(flipTime, () {
      turning = false;
      toggle();
    });
  }

  double get progress =>
      (1 - left.inMilliseconds / duration.inMilliseconds).clamp(0, 1);
  double sample() {
    final end = deadline;
    if (end == null) return progress;
    return (1 -
            end.difference(DateTime.now()).inMicroseconds /
                duration.inMicroseconds)
        .clamp(0, 1);
  }

  static const flipTime = Duration(milliseconds: 780);
  void suggest(TaskItem? task) {
    if (!started &&
        !_picked &&
        task != null &&
        !task.isCompleted &&
        !task.isTrashed) {
      taskId = task.id;
      title = task.title;
    }
  }

  void choose(TaskItem? task) {
    if (started) return;
    _picked = true;
    taskId = task?.id;
    title = task?.title ?? '自由专注';
    notifyListeners();
  }

  bool _edited = false;
  Future<void> loadDurations() async {
    final prefs = await SharedPreferences.getInstance();
    if (_disposed || started || _edited) return;
    final n = prefs.getInt('focusSeconds');
    if (n != null && n >= 1 && n <= 10800) duration = Duration(seconds: n);
    left = duration;
    notifyListeners();
  }

  Future<void> configure(Duration value) async {
    if (started || value.inSeconds < 1 || value.inSeconds > 10800) return;
    _edited = true;
    duration = value;
    left = value;
    notifyListeners();
    await (await SharedPreferences.getInstance())
        .setInt('focusSeconds', value.inSeconds);
  }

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
    if (left > duration) left = duration;
    if (left <= Duration.zero) {
      reset();
      onEnd?.call();
    } else {
      notifyListeners();
    }
  }

  void toggle() {
    if (deadline == null) {
      final now = DateTime.now();

      deadline = now.add(left);
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        final now = DateTime.now();
        if (deadline!.difference(now).inMilliseconds <= 0 ||
            (deadline!.difference(now).inMilliseconds + 999) ~/ 1000 !=
                (left.inMilliseconds + 999) ~/ 1000) {
          tick(now);
        }
      });
    } else {
      tick(DateTime.now());
      if (!running) return;
      _timer?.cancel();
      deadline = null;
      if (left == duration) left -= const Duration(milliseconds: 1);
    }
    unawaited(
        ReminderService.instance.scheduleFocus(deadline, '$title · 专注结束'));
    notifyListeners();
  }

  void reset() {
    _timer?.cancel();
    unawaited(ReminderService.instance.scheduleFocus(null, ''));
    deadline = null;
    _turn?.cancel();
    turning = false;
    left = duration;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _turn?.cancel();
    _timer?.cancel();
    super.dispose();
  }
}

void announceFocus(BuildContext context, FocusClock clock) {
  const text = '专注结束，休息一下吧';
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('${clock.title} · $text')));
  unawaited(ReminderService.instance.showWindowsToast(text, clock.title));
}

class FocusPage extends StatelessWidget {
  final FocusClock clock;
  final AppController controller;
  final bool wide;
  final VoidCallback? expandSidebar;
  const FocusPage(
      {super.key,
      required this.clock,
      required this.controller,
      required this.wide,
      this.expandSidebar});

  Future<void> editTime(BuildContext context) async {
    final minutes = TextEditingController(text: '${clock.duration.inMinutes}');
    final seconds = TextEditingController(
        text: (clock.duration.inSeconds % 60).toString().padLeft(2, '0'));
    String? error;
    final result = await showDialog<Duration>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, rebuild) {
              void submit() {
                final m = int.tryParse(minutes.text) ?? 0;
                final s = int.tryParse(seconds.text) ?? 0;
                final n = m * 60 + s;
                if (n < 1 || n > 10800 || s > 59) {
                  rebuild(() => error = '请设置 1 秒到 180 分钟，秒数小于 60');
                  return;
                }
                Navigator.pop(ctx, Duration(seconds: n));
              }

              Widget field(TextEditingController ctrl, String label) =>
                  Expanded(
                      child: TextField(
                          controller: ctrl,
                          autofocus: label == '分钟',
                          onTap: () => ctrl.selection = TextSelection(
                              baseOffset: 0, extentOffset: ctrl.text.length),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(
                                label == '分钟' ? 3 : 2)
                          ],
                          textAlign: TextAlign.center,
                          onSubmitted: (_) => submit(),
                          decoration: InputDecoration(
                              labelText: label,
                              border: const OutlineInputBorder())));
              return AlertDialog(
                  title: const Text('设置时长'),
                  content: SizedBox(
                      width: 260,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const SizedBox(height: 8),
                        Row(children: [
                          field(minutes, '分钟'),
                          const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: Text(':')),
                          field(seconds, '秒')
                        ]),
                        if (error != null)
                          Text(error!,
                              style: TextStyle(
                                  color: Theme.of(ctx).colorScheme.error))
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('取消')),
                    FilledButton(onPressed: submit, child: const Text('确定'))
                  ]);
            }));
    if (result != null) await clock.configure(result);
    // The dialog's text fields stay mounted until its exit transition finishes.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    minutes.dispose();
    seconds.dispose();
  }

  Widget controls(BuildContext context, bool compact) {
    final cs = Theme.of(context).colorScheme;
    final active = clock.started;
    final tasks = controller.widgetTasks;
    final task = tasks.where((t) => t.id == clock.taskId).firstOrNull;
    final title = active ? clock.title : task?.title ?? '自由专注';
    const presets = [15, 25, 45];
    final minutes = presets
        .where((m) => Duration(minutes: m) == clock.duration)
        .firstOrNull;
    final time = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(clock.label,
            style: TextStyle(
                fontSize: compact ? 48 : 62,
                height: 1.15,
                letterSpacing: -1,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()])));
    return SizedBox(
        width: 260,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
              height: 48,
              child: Center(
                  child: active
                      ? Text(title,
                          maxLines: 1, overflow: TextOverflow.ellipsis)
                      : PopupMenuButton<String>(
                          tooltip: '选择任务',
                          initialValue: task?.id ?? '',
                          onSelected: (id) => clock.choose(
                              tasks.where((t) => t.id == id).firstOrNull),
                          itemBuilder: (_) => [
                                const PopupMenuItem(
                                    value: '', child: Text('自由专注')),
                                for (final t in tasks)
                                  PopupMenuItem(
                                      value: t.id,
                                      child: Text(t.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis))
                              ],
                          child: SizedBox(
                              height: 48,
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SizedBox(width: 22),
                                    Flexible(
                                        child: Text(title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 16,
                                                color: cs.onSurfaceVariant))),
                                    Icon(Icons.keyboard_arrow_down_rounded,
                                        size: 22, color: cs.onSurfaceVariant)
                                  ]))))),
          if (active)
            time
          else
            PopupMenuButton<int>(
                tooltip: '设置时长',
                initialValue: minutes ?? 0,
                onSelected: (m) {
                  if (m == 0) {
                    editTime(context);
                  } else {
                    clock.configure(Duration(minutes: m));
                  }
                },
                itemBuilder: (_) => [
                      for (final m in presets)
                        PopupMenuItem(value: m, child: Text('$m 分')),
                      const PopupMenuItem(value: 0, child: Text('自定义'))
                    ],
                child: time),
          SizedBox(height: compact ? 8 : 16),
          SizedBox(
              key: const ValueKey('focusActions'),
              width: 216,
              height: 52,
              child: FilledButton(
                  onPressed: clock.turning
                      ? null
                      : active
                          ? clock.toggle
                          : () {
                              if (task == null && clock.taskId != null) {
                                clock.choose(null);
                              }
                              clock.begin();
                            },
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                            clock.running
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 24),
                        const SizedBox(width: 8),
                        Text(
                            clock.turning
                                ? '准备'
                                : clock.running
                                    ? '暂停'
                                    : active
                                        ? '继续'
                                        : '开始',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 32)
                      ]))),
          SizedBox(
              height: 48,
              child: active
                  ? TextButton(onPressed: clock.reset, child: const Text('重置'))
                  : null)
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ColoredBox(
        color: cs.surface,
        child: Column(children: [
          if (wide)
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Row(children: [
                  if (expandSidebar != null)
                    IconButton(
                        tooltip: '展开侧边栏',
                        onPressed: expandSidebar,
                        icon: const Icon(Icons.menu)),
                  Text('番茄钟',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w600)),
                ])),
          Expanded(child: LayoutBuilder(builder: (context, box) {
            final compact = box.maxHeight < 570;
            final size = math.min(
                box.maxWidth - 36,
                (box.maxHeight - (compact ? 232.0 : 260.0))
                    .clamp(132.0, 400.0));
            return SingleChildScrollView(
                child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Center(
                        child: Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: 18, vertical: 8),
                            child: ListenableBuilder(
                                listenable: clock,
                                builder: (context, _) {
                                  final glass = SizedBox.square(
                                      dimension: size,
                                      child: FocusGlass(
                                          progress: clock.progress,
                                          sample: clock.sample,
                                          started: clock.started,
                                          flowing: clock.running,
                                          turns: clock.turns));
                                  return Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        glass,
                                        SizedBox(height: compact ? 0 : 4),
                                        controls(context, compact)
                                      ]);
                                })))));
          }))
        ]));
  }
}
