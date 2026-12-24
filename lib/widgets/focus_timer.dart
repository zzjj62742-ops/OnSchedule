import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:audioplayers/audioplayers.dart';
import 'package:onschedule/language.dart';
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
    title = task?.title ?? tr('自由专注', 'Free focus');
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
  String title = tr('自由专注', 'Free focus');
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

  AudioPlayer? _music;
  bool music = false;
  Future<void> sound() async {
    try {
      if (music && running) {
        final player = _music ??= AudioPlayer();
        await player.setReleaseMode(ReleaseMode.loop);
        if (music && running) {
          await player.play(AssetSource('focus.wav'), volume: .48);
        }
      } else {
        await _music?.stop();
      }
    } catch (_) {
      if (!_disposed) {
        music = false;
        notifyListeners();
      }
    }
  }

  void toggleMusic() {
    music = !music;
    notifyListeners();
    unawaited(sound());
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
    unawaited(sound());
    unawaited(ReminderService.instance.scheduleFocus(
        deadline, tr('$title · 专注结束', '$title · Session complete')));
    notifyListeners();
  }

  void reset() {
    _timer?.cancel();
    unawaited(ReminderService.instance.scheduleFocus(null, ''));
    deadline = null;
    _turn?.cancel();
    turning = false;
    unawaited(sound());
    left = duration;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_music?.dispose());
    _turn?.cancel();
    _timer?.cancel();
    super.dispose();
  }
}

void announceFocus(BuildContext context, FocusClock clock) {
  final text = tr('专注结束，休息一下吧', 'Time for a break');
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('${clock.title} · $text')));
  unawaited(ReminderService.instance.showWindowsToast(text, clock.title));
}

class FocusPage extends StatelessWidget {
  final FocusClock clock;
  final AppController controller;
  final bool wide;

  const FocusPage({
    super.key,
    required this.clock,
    required this.controller,
    required this.wide,
  });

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
                  rebuild(() => error = tr('请设置 1 秒到 180 分钟，秒数小于 60',
                      'Use 1 second to 180 minutes. Seconds must be under 60.'));
                  return;
                }
                Navigator.pop(ctx, Duration(seconds: n));
              }

              Widget field(TextEditingController ctrl, String label) =>
                  Expanded(
                      child: TextField(
                          controller: ctrl,
                          autofocus: label == tr('分钟', 'Minutes'),
                          onTap: () => ctrl.selection = TextSelection(
                              baseOffset: 0, extentOffset: ctrl.text.length),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(
                                label == tr('分钟', 'Minutes') ? 3 : 2)
                          ],
                          textAlign: TextAlign.center,
                          onSubmitted: (_) => submit(),
                          decoration: InputDecoration(
                              labelText: label,
                              border: const OutlineInputBorder())));
              return AlertDialog(
                  title: Text(tr('设置时长', 'Duration')),
                  content: SizedBox(
                      width: 420,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const SizedBox(height: 8),
                        Row(children: [
                          field(minutes, tr('分钟', 'Minutes')),
                          const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: Text(':')),
                          field(seconds, tr('秒', 'Seconds'))
                        ]),
                        if (error != null)
                          Text(error!,
                              style: TextStyle(
                                  color: Theme.of(ctx).colorScheme.error))
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(tr('取消', 'Cancel'))),
                    FilledButton(onPressed: submit, child: Text(tr('确定', 'OK')))
                  ]);
            }));
    if (result != null) await clock.configure(result);
    // The dialog's text fields stay mounted until its exit transition finishes.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    minutes.dispose();
    seconds.dispose();
  }

  bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Widget controls(BuildContext context, bool compact, Widget glass) {
    final cs = Theme.of(context).colorScheme;
    final active = clock.started;
    final tasks = controller.widgetTasks;
    final task = tasks.where((t) => t.id == clock.taskId).firstOrNull;
    final title = active
        ? clock.title
        : task?.title ??
            (android ? tr('选择任务', 'Choose task') : tr('自由专注', 'Free focus'));
    void begin() {
      if (clock.started) return;
      if (task == null && clock.taskId != null) clock.choose(null);
      clock.begin();
    }

    const presets = [15, 25, 45];
    final minutes = presets
        .where((m) => Duration(minutes: m) == clock.duration)
        .firstOrNull;
    final time = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(clock.label,
            style: TextStyle(
                fontSize: compact ? 36 : 46,
                height: 1.15,
                letterSpacing: -1,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()])));
    return SizedBox(
        width: double.infinity,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
              height: 48,
              child: Center(
                  child: active
                      ? Text(title,
                          maxLines: 1, overflow: TextOverflow.ellipsis)
                      : PopupMenuButton<String>(
                          tooltip: tr('选择任务', 'Choose task'),
                          initialValue: task?.id ?? '',
                          onSelected: (id) => clock.choose(
                              tasks.where((t) => t.id == id).firstOrNull),
                          itemBuilder: (_) => [
                                PopupMenuItem(
                                    value: '',
                                    child: Text(tr('自由专注', 'Free focus'))),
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
                                    Flexible(
                                        child: Text(title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 14,
                                                color: cs.onSurfaceVariant))),
                                    Icon(Icons.keyboard_arrow_down_rounded,
                                        size: 18, color: cs.onSurfaceVariant)
                                  ]))))),
          const SizedBox(height: 12),
          if (android)
            _SwipeGlass(onStart: active ? null : begin, child: glass)
          else
            glass,
          const SizedBox(height: 10),
          if (active)
            time
          else
            PopupMenuButton<int>(
                tooltip: tr('设置时长', 'Duration'),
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
                        PopupMenuItem(
                            value: m, child: Text(tr('$m 分', '$m min'))),
                      PopupMenuItem(value: 0, child: Text(tr('自定义', 'Custom')))
                    ],
                child: time),
          SizedBox(height: compact ? 8 : 16),
          SizedBox(
              key: const ValueKey('focusActions'),
              width: 196,
              height: 50,
              child: android && (!active || clock.turning)
                  ? null
                  : active
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                              IconButton.outlined(
                                  tooltip: tr('音乐', 'Music'),
                                  onPressed: clock.toggleMusic,
                                  icon: Icon(clock.music
                                      ? Icons.music_note
                                      : Icons.music_off_outlined)),
                              IconButton.filled(
                                  tooltip: clock.running
                                      ? tr('暂停', 'Pause')
                                      : tr('继续', 'Resume'),
                                  onPressed:
                                      clock.turning ? null : clock.toggle,
                                  iconSize: 28,
                                  padding: const EdgeInsets.all(10),
                                  icon: Icon(clock.running
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded)),
                              IconButton.outlined(
                                  tooltip: tr('重置', 'Reset'),
                                  icon: const Icon(Icons.restart_alt_rounded),
                                  onPressed: () async {
                                    final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                                title: Text(tr('重置本次专注？',
                                                    'Reset this session?')),
                                                actions: [
                                                  TextButton(
                                                      onPressed: () =>
                                                          Navigator.pop(ctx),
                                                      child: Text(
                                                          tr('取消', 'Cancel'))),
                                                  FilledButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                              ctx, true),
                                                      child: Text(
                                                          tr('重置', 'Reset')))
                                                ]));
                                    if (ok == true && context.mounted) {
                                      clock.reset();
                                    }
                                  })
                            ])
                      : FilledButton(
                          onPressed: begin,
                          child: Text(tr('开始', 'Start'),
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)))),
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
                  Text(tr('番茄钟', 'Focus'),
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w600)),
                ])),
          Expanded(child: LayoutBuilder(builder: (context, box) {
            final compact = box.maxHeight < 570;
            final size = math.min(
                box.maxWidth - 36,
                (box.maxHeight - (compact ? 190.0 : 228.0))
                    .clamp(132.0, 490.0));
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
                                          forwardFlip: android,
                                          label: tr('沙漏', 'Hourglass'),
                                          flipDuration: FocusClock.flipTime,
                                          progress: clock.progress,
                                          sample: clock.sample,
                                          started: clock.started,
                                          flowing: clock.running,
                                          turns: clock.turns));
                                  return controls(context, compact, glass);
                                })))));
          }))
        ]));
  }
}

class _SwipeGlass extends StatefulWidget {
  const _SwipeGlass({required this.onStart, required this.child});
  final VoidCallback? onStart;
  final Widget child;
  @override
  State<_SwipeGlass> createState() => _SwipeGlassState();
}

class _SwipeGlassState extends State<_SwipeGlass> {
  double dy = 0;
  @override
  Widget build(BuildContext context) {
    final start = widget.onStart;
    return Semantics(
        hint: start == null
            ? null
            : tr('向上滑动沙漏开始专注', 'Swipe up to start focusing'),
        onTap: start,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onVerticalDragStart: start == null ? null : (_) => dy = 0,
          onVerticalDragUpdate: start == null ? null : (d) => dy += d.delta.dy,
          onVerticalDragEnd: start == null
              ? null
              : (_) {
                  if (dy <= -30) start();
                },
          child: widget.child,
        ));
  }
}
