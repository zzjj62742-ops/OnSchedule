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

  void settings(BuildContext context) {
    showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('计时设置'),
                insetPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                content: SizedBox(
                    width: 320,
                    child: SingleChildScrollView(
                        child: ListenableBuilder(
                            listenable: clock,
                            builder: (context, _) => optionsPanel(context)))),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('完成'))
                ]));
  }

  Widget optionsPanel(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tasks = controller.widgetTasks;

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
              onPressed: () => m == null
                  ? editTime(context)
                  : clock.configure(Duration(minutes: m)),
              child: Text(m == null ? '自定义' : '$m 分',
                  style: const TextStyle(fontSize: 14))));
    }

    return Column(mainAxisSize: MainAxisSize.min, children: [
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
          onSelectionChanged: (v) => clock.reset(v.first)),
      SizedBox(height: 12),
      Row(children: [for (final m in options) preset(m), preset(null)]),
      if (!clock.rest) ...[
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
                    onChanged: (v) =>
                        clock.choose(tasks.where((t) => t.id == v).firstOrNull),
                  )))
                ]))),
      ]
    ]);
  }

  Widget controls(BuildContext context, bool compact) {
    final cs = Theme.of(context).colorScheme;
    final active = clock.started;
    const sideWidth = 56.0;
    const dividerWidth = 1.0;
    const iconSize = 25.0;
    const gap = 8.0;
    return SizedBox(
        width: 260,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Material(
              color: Colors.transparent,
              child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: active ? null : () => editTime(context),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(clock.label,
                          style: TextStyle(
                              fontSize: compact ? 48 : 62,
                              height: 1.15,
                              letterSpacing: -1,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ]))))),
          if (!clock.rest && clock.taskId != null)
            Text(clock.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: cs.onSurfaceVariant)),
          SizedBox(height: compact ? 8 : 16),
          Material(
              key: const ValueKey('focusActions'),
              color: cs.primary,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                  height: 52,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                            child: TextButton(
                                style: TextButton.styleFrom(
                                    foregroundColor: cs.onPrimary,
                                    disabledForegroundColor:
                                        cs.onPrimary.withAlpha(190),
                                    shape: const RoundedRectangleBorder(),
                                    // Match the space occupied by the icon and gap on the left
                                    // to the divider and settings area on the right.
                                    padding: const EdgeInsets.only(
                                        left: sideWidth +
                                            dividerWidth -
                                            iconSize -
                                            gap)),
                                onPressed: clock.turning
                                    ? null
                                    : active
                                        ? clock.toggle
                                        : clock.begin,
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                          clock.running
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                          color: cs.onPrimary,
                                          size: iconSize),
                                      const SizedBox(width: gap),
                                      Flexible(
                                          child: Text(
                                              clock.turning
                                                  ? '准备'
                                                  : clock.running
                                                      ? '暂停'
                                                      : active
                                                          ? '继续'
                                                          : clock.rest
                                                              ? '休息'
                                                              : '开始',
                                              style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600)))
                                    ]))),
                        VerticalDivider(
                            width: dividerWidth,
                            thickness: 1,
                            indent: 14,
                            endIndent: 14,
                            color: cs.onPrimary.withAlpha(100)),
                        SizedBox(
                            width: sideWidth,
                            child: IconButton(
                                style: IconButton.styleFrom(
                                    foregroundColor: cs.onPrimary,
                                    shape: const RoundedRectangleBorder(),
                                    padding: const EdgeInsets.only(right: 4)),
                                tooltip: active ? '重置' : '计时设置',
                                onPressed: active
                                    ? () => clock.reset(clock.rest)
                                    : () => settings(context),
                                icon: Icon(
                                    active
                                        ? Icons.refresh_rounded
                                        : Icons.tune_rounded,
                                    size: 22)))
                      ])))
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
                (box.maxHeight - (compact ? 188.0 : 218.0))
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
                                          turns: clock.turns,
                                          rest: clock.rest));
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
