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
  bool rest = false;
  bool _disposed = false;
  bool _picked = false;
  Duration focusDuration = const Duration(minutes: 25);
  Duration breakDuration = const Duration(minutes: 5);
  Duration get duration => rest ? breakDuration : focusDuration;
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
    Duration read(String key, int minutes) {
      final n = prefs.getInt(key);
      return n != null && n >= 1 && n <= 10800
          ? Duration(seconds: n)
          : Duration(minutes: minutes);
    }

    focusDuration = read('focusSeconds', 25);
    breakDuration = read('breakSeconds', 5);
    left = duration;
    notifyListeners();
  }

  Future<void> configure(Duration value) async {
    if (started || value.inSeconds < 1 || value.inSeconds > 10800) return;
    final key = rest ? 'breakSeconds' : 'focusSeconds';
    _edited = true;
    if (rest) {
      breakDuration = value;
    } else {
      focusDuration = value;
    }
    left = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setInt(key, value.inSeconds);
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
      reset(!rest);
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
    unawaited(ReminderService.instance
        .scheduleFocus(deadline, rest ? '休息结束' : '$title · 专注结束'));
    notifyListeners();
  }

  void reset(bool toRest) {
    _timer?.cancel();
    unawaited(ReminderService.instance.scheduleFocus(null, ''));
    rest = toRest;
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
  final text = clock.rest ? '专注结束，休息一下吧' : '休息结束，可以继续专注了';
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
                  title: Text(clock.rest ? '设置休息时长' : '设置专注时长'),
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

  Widget controls(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tasks = controller.widgetTasks;
    final active = clock.started;
    final options = clock.rest ? [5, 10, 15] : [15, 25, 45];
    final custom = !options.any((m) => clock.duration == Duration(minutes: m));
    Widget preset(int? m) {
      final selected =
          m == null ? custom : Duration(minutes: m) == clock.duration;
      return Expanded(
          child: TextButton(
              style: TextButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: EdgeInsets.zero,
                  backgroundColor:
                      selected ? cs.primaryContainer : Colors.transparent,
                  foregroundColor:
                      selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
              onPressed: active
                  ? null
                  : () => m == null
                      ? editTime(context)
                      : clock.configure(Duration(minutes: m)),
              child: Text(m == null ? '自定义' : '$m 分',
                  style: const TextStyle(fontSize: 14))));
    }

    return SizedBox(
        width: 340,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                    value: false,
                    label: Text('专注'),
                    icon: Icon(Icons.center_focus_strong_outlined, size: 18)),
                ButtonSegment(
                    value: true,
                    label: Text('休息'),
                    icon: Icon(Icons.coffee_outlined, size: 18)),
              ],
              selected: {clock.rest},
              onSelectionChanged: active ? null : (v) => clock.reset(v.first)),
          const SizedBox(height: 18),
          Material(
              color: Colors.transparent,
              child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: active ? null : () => editTime(context),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(clock.label,
                          style: TextStyle(
                              fontSize: 86,
                              height: 1.15,
                              letterSpacing: -3,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ]))))),
          const SizedBox(height: 8),
          SizedBox(
              height: 48,
              child: active
                  ? Center(
                      child: Text(
                          clock.turning
                              ? '准备开始'
                              : clock.running
                                  ? (clock.rest ? '休息中' : '专注中')
                                  : '已暂停',
                          style: TextStyle(
                              color: cs.primary, fontWeight: FontWeight.w600)))
                  : Row(children: [
                      for (final m in options) preset(m),
                      preset(null)
                    ])),
          const SizedBox(height: 16),
          DecoratedBox(
              decoration: BoxDecoration(
                  border: Border.all(color: cs.outlineVariant),
                  color: cs.surface.withAlpha(180),
                  borderRadius: BorderRadius.circular(14)),
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: [
                    Icon(Icons.task_alt, size: 19, color: cs.primary),
                    const SizedBox(width: 10),
                    Expanded(
                        child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                      isExpanded: true,
                      borderRadius: BorderRadius.circular(14),
                      value: tasks.any((t) => t.id == clock.taskId)
                          ? clock.taskId
                          : '',
                      disabledHint: Text(clock.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('自由专注')),
                        for (final t in tasks)
                          DropdownMenuItem(
                              value: t.id,
                              child: Text(t.title,
                                  maxLines: 1, overflow: TextOverflow.ellipsis))
                      ],
                      onChanged: active
                          ? null
                          : (v) => clock.choose(
                              tasks.where((t) => t.id == v).firstOrNull),
                    )))
                  ]))),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(
                child: SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                        onPressed: clock.turning
                            ? null
                            : active
                                ? clock.toggle
                                : clock.begin,
                        icon: Icon(
                            clock.running
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 25),
                        label: Text(
                            clock.turning
                                ? '准备中'
                                : clock.running
                                    ? '暂停'
                                    : active
                                        ? '继续'
                                        : clock.rest
                                            ? '开始休息'
                                            : '开始专注',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600))))),
            const SizedBox(width: 14),
            SizedBox.square(
                dimension: 52,
                child: IconButton.outlined(
                    tooltip: '重置',
                    onPressed: active ? () => clock.reset(clock.rest) : null,
                    icon: const Icon(Icons.refresh_rounded)))
          ])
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
            final side = box.maxWidth >= 705;
            final double size = side
                ? math.min(435, box.maxWidth * .47)
                : math.min(
                    box.maxWidth - 40, (box.maxHeight * .41).clamp(180, 350));
            return SingleChildScrollView(
                child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Center(
                        child: Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: side ? 20 : 18, vertical: 16),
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
                                          turns: clock.turns,
                                          rest: clock.rest));
                                  if (side) {
                                    return Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          glass,
                                          SizedBox(
                                              width: math.min(
                                                  64, box.maxWidth * .045)),
                                          Flexible(child: controls(context))
                                        ]);
                                  }
                                  return Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        glass,
                                        const SizedBox(height: 14),
                                        controls(context)
                                      ]);
                                })))));
          }))
        ]));
  }
}
