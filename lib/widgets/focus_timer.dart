import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:audioplayers/audioplayers.dart';
import 'package:onschedule/language.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';
import '../models/synced_prefs.dart';
import '../models/task_item.dart';
import '../services/reminder_service.dart';
import '../state/app_controller.dart';

class FocusClock extends ChangeNotifier {
  bool _disposed = false;
  bool _picked = false;
  Duration duration = const Duration(minutes: 25);
  Duration breakDuration = const Duration(minutes: 5);
  bool autoStartBreak = false;
  bool stopwatchMode = false;
  bool inBreak = false;
  Duration elapsed = Duration.zero;
  DateTime? _swStartedAt;
  void Function(int seconds, String mode)? onSessionComplete;
  bool get running => stopwatchMode ? _swStartedAt != null : deadline != null;
  bool? dim;
  void setDim(bool value) {
    dim = value;
    notifyListeners();
  }

  bool get started =>
      stopwatchMode ? (running || elapsed > Duration.zero) : (running || left != duration);
  void begin() {
    if (!started) toggle();
  }

  void setStopwatchMode(bool value) {
    if (started || stopwatchMode == value) return;
    stopwatchMode = value;
    inBreak = false;
    elapsed = Duration.zero;
    _swStartedAt = null;
    left = duration;
    notifyListeners();
  }

  void applySyncedPrefs(SyncedPrefs prefs) {
    breakDuration = Duration(seconds: prefs.breakDurationSeconds.clamp(60, 3600));
    autoStartBreak = prefs.autoStartBreak;
    if (!started && !_edited) {
      duration = Duration(seconds: prefs.focusDurationSeconds.clamp(60, 10800));
      left = duration;
      stopwatchMode = prefs.focusStopwatchDefault;
    }
    notifyListeners();
  }

  void skipBreak() {
    if (!inBreak) return;
    _timer?.cancel();
    deadline = null;
    inBreak = false;
    left = duration;
    unawaited(sound());
    unawaited(ReminderService.instance.scheduleFocus(null, ''));
    notifyListeners();
  }

  void finishStopwatch() {
    if (!stopwatchMode) return;
    if (_swStartedAt != null) {
      elapsed += DateTime.now().difference(_swStartedAt!);
      _swStartedAt = null;
    }
    _timer?.cancel();
    final sec = elapsed.inSeconds;
    elapsed = Duration.zero;
    unawaited(sound());
    if (sec >= 10) {
      onSessionComplete?.call(sec, 'stopwatch');
    }
    notifyListeners();
  }

  double get progress {
    if (stopwatchMode) return 0;
    final total = inBreak ? breakDuration : duration;
    if (total.inMilliseconds <= 0) return 0;
    return (1 - left.inMilliseconds / total.inMilliseconds).clamp(0, 1);
  }

  double sample() {
    if (stopwatchMode) return 0;
    final end = deadline;
    if (end == null) return progress;
    final total = inBreak ? breakDuration : duration;
    if (total.inMicroseconds <= 0) return 0;
    return (1 -
            end.difference(DateTime.now()).inMicroseconds /
                total.inMicroseconds)
        .clamp(0, 1);
  }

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
    if (stopwatchMode) {
      final live = _swStartedAt == null
          ? elapsed
          : elapsed + DateTime.now().difference(_swStartedAt!);
      final seconds = live.inSeconds;
      final m = (seconds ~/ 60).toString().padLeft(2, '0');
      final s = (seconds % 60).toString().padLeft(2, '0');
      return '$m:$s';
    }
    final seconds = (left.inMilliseconds + 999) ~/ 1000;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  void tick(DateTime now) {
    if (stopwatchMode) {
      if (_swStartedAt != null) notifyListeners();
      return;
    }
    if (deadline == null) return;
    final total = inBreak ? breakDuration : duration;
    left = deadline!.difference(now);
    if (left > total) left = total;
    if (left <= Duration.zero) {
      if (!inBreak) {
        onSessionComplete?.call(duration.inSeconds, 'countdown');
        if (autoStartBreak && breakDuration.inSeconds > 0) {
          _timer?.cancel();
          inBreak = true;
          left = breakDuration;
          deadline = now.add(left);
          _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
            tick(DateTime.now());
          });
          unawaited(ReminderService.instance.scheduleFocus(
              deadline, tr('短休息结束', 'Break complete')));
          notifyListeners();
          onEnd?.call();
          return;
        }
      }
      inBreak = false;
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
    if (stopwatchMode) {
      if (_swStartedAt == null) {
        _swStartedAt = DateTime.now();
        _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
          if (_swStartedAt != null) notifyListeners();
        });
      } else {
        elapsed += DateTime.now().difference(_swStartedAt!);
        _swStartedAt = null;
        _timer?.cancel();
      }
      unawaited(sound());
      notifyListeners();
      return;
    }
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
    _swStartedAt = null;
    elapsed = Duration.zero;
    inBreak = false;
    unawaited(sound());
    left = duration;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_music?.dispose());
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
  final VoidCallback? onClose;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onEnterFloatingBar;

  const FocusPage({
    super.key,
    required this.clock,
    required this.controller,
    required this.wide,
    this.onClose,
    this.onOpenSettings,
    this.onEnterFloatingBar,
  });

  Future<void> _showStatsDialog(BuildContext context) async {
    final cs = Theme.of(context).colorScheme;
    final sessions = controller.focusSessions;
    final todayMin = controller.todayFocusMinutes;
    final weekMin = controller.weekFocusMinutes;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('专注统计', 'Focus stats')),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('今日 $todayMin 分钟 · 本周 $weekMin 分钟',
                    'Today ${todayMin}m · Week ${weekMin}m'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: cs.primary,
                ),
              ),
              const SizedBox(height: 12),
              if (sessions.isEmpty)
                Text(
                  tr('还没有专注记录，开始一次吧', 'No focus sessions yet.'),
                  style: TextStyle(color: cs.onSurfaceVariant),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final s in sessions.take(15))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            s.mode == 'stopwatch'
                                ? Icons.timer_rounded
                                : Icons.hourglass_bottom_rounded,
                            size: 18,
                          ),
                          title: Text(s.taskTitle,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Text(
                            tr('${s.minutes < 1 ? 1 : s.minutes} 分钟',
                                '${s.minutes < 1 ? 1 : s.minutes}m'),
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('完成', 'Done')),
          ),
        ],
      ),
    );
  }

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

  Future<void> resetSession(BuildContext context) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(tr('重置本次专注？', 'Reset this session?')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(tr('取消', 'Cancel'))),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(tr('重置', 'Reset')))
                ]));
    if (ok == true && context.mounted && clock.started) clock.reset();
  }

  Widget durationMenu(BuildContext context, Widget child) =>
      PopupMenuButton<int>(
          tooltip: tr('设置时长', 'Duration'),
          onSelected: (m) {
            if (clock.started) return;
            if (m == 0) {
              editTime(context);
            } else {
              clock.configure(Duration(minutes: m));
            }
          },
          itemBuilder: (_) => [
                for (final m in [15, 25, 45])
                  PopupMenuItem(value: m, child: Text(tr('$m 分', '$m min'))),
                PopupMenuItem(value: 0, child: Text(tr('自定义', 'Custom')))
              ],
          child: child);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: clock,
      builder: (context, _) {
        final dark =
            clock.dim ?? Theme.of(context).brightness == Brightness.dark;
        final bg = dark ? const Color(0xff171a22) : const Color(0xfff3f4fa);
        final ink = dark ? const Color(0xfff1f3fa) : const Color(0xff191b20);
        final muted = dark ? const Color(0xffa6abbb) : const Color(0xff777b86);
        final blue = dark ? const Color(0xff7195ff) : const Color(0xff4772fa);
        final active = clock.started;
        final tasks = controller.widgetTasks;
        final task = tasks.where((t) => t.id == clock.taskId).firstOrNull;
        final title = clock.taskId == null
            ? tr('专注', 'Focus')
            : active
                ? clock.title
                : task?.title ?? tr('专注', 'Focus');
        void begin() {
          if (active) return;
          if (task == null && clock.taskId != null) clock.choose(null);
          clock.begin();
        }

        final taskText = Text(title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 18, color: ink, fontWeight: FontWeight.w500));
        final selector = active
            ? taskText
            : PopupMenuButton<String>(
                tooltip: tr('选择任务', 'Choose task'),
                initialValue: task?.id ?? '',
                onSelected: (id) =>
                    clock.choose(tasks.where((t) => t.id == id).firstOrNull),
                itemBuilder: (_) => [
                      PopupMenuItem(
                          value: '', child: Text(tr('自由专注', 'Free focus'))),
                      for (final t in tasks)
                        PopupMenuItem(
                            value: t.id,
                            child: Text(t.title,
                                maxLines: 2, overflow: TextOverflow.ellipsis))
                    ],
                child: SizedBox(
                    height: 48,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox(width: 22),
                      Flexible(child: taskText),
                      Icon(Icons.chevron_right_rounded,
                          size: 22, color: muted.withAlpha(105))
                    ])));
        return Material(
            color: bg,
            child: SafeArea(
                child: Column(children: [
              Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: wide ? 18 : 6, vertical: 4),
                  child: Row(children: [
                    if (wide)
                      Text(tr('番茄钟', 'Focus'),
                          style: TextStyle(
                              color: ink,
                              fontSize: 21,
                              fontWeight: FontWeight.w600))
                    else
                      IconButton(
                          onPressed: onClose,
                          tooltip: tr('收起', 'Collapse'),
                          icon: Icon(Icons.keyboard_arrow_down_rounded,
                              size: 31, color: ink)),
                    const Spacer(),
                    if (onEnterFloatingBar != null &&
                        defaultTargetPlatform == TargetPlatform.windows)
                      IconButton(
                        tooltip: tr('悬浮聚焦条', 'Floating bar'),
                        icon: Icon(Icons.picture_in_picture_alt_outlined,
                            color: ink, size: 20),
                        onPressed: onEnterFloatingBar,
                      ),
                    IconButton(
                        tooltip: dark
                            ? tr('浅色模式', 'Light mode')
                            : tr('深色模式', 'Dark mode'),
                        icon: Icon(
                            dark
                                ? Icons.dark_mode_outlined
                                : Icons.wb_sunny_outlined,
                            color: ink),
                        onPressed: () => clock.setDim(!dark)),
                    PopupMenuButton<int>(
                        tooltip: tr('更多', 'More'),
                        icon: Icon(Icons.more_vert_rounded, color: ink),
                        onSelected: (i) {
                          if (i == 0) {
                            clock.toggleMusic();
                          } else if (i == 1) {
                            resetSession(context);
                          } else if (i == 2) {
                            editTime(context);
                          } else if (i == 3) {
                            clock.setStopwatchMode(!clock.stopwatchMode);
                          } else if (i == 4) {
                            _showStatsDialog(context);
                          } else if (i == 5) {
                            onOpenSettings?.call();
                          }
                        },
                        itemBuilder: (_) => [
                              PopupMenuItem(
                                  value: 4,
                                  child: Text(tr('专注统计', 'Focus stats'))),
                              if (!active)
                                PopupMenuItem(
                                    value: 3,
                                    child: Text(clock.stopwatchMode
                                        ? tr('切换为倒计时', 'Countdown mode')
                                        : tr('切换为正计时', 'Stopwatch mode'))),
                              if (!active && !clock.stopwatchMode)
                                PopupMenuItem(
                                    value: 2,
                                    child: Text(tr('自定义时长', 'Custom duration'))),
                              PopupMenuItem(
                                  value: 0,
                                  child: Text(clock.music
                                      ? tr('关闭音乐', 'Mute music')
                                      : tr('开启音乐', 'Play music'))),
                              if (active)
                                PopupMenuItem(
                                    value: 1, child: Text(tr('重置', 'Reset'))),
                              if (onOpenSettings != null)
                                PopupMenuItem(
                                    value: 5,
                                    child: Text(tr('番茄钟设置', 'Focus settings'))),
                            ])
                  ])),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(Icons.bar_chart_rounded,
                          size: 15, color: blue),
                      label: Text(
                        tr(
                          '今日 ${controller.todayFocusMinutes}m · 本周 ${controller.weekFocusMinutes}m',
                          'Today ${controller.todayFocusMinutes}m · Wk ${controller.weekFocusMinutes}m',
                        ),
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () => _showStatsDialog(context),
                    ),
                    if (clock.inBreak)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(tr('短休息中 · 跳过', 'Break · Skip')),
                        onPressed: clock.skipBreak,
                      ),
                    if (clock.stopwatchMode && active)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(tr('完成并记录', 'Finish & log')),
                        onPressed: clock.finishStopwatch,
                      ),
                  ],
                ),
              ),
              Expanded(child: LayoutBuilder(builder: (ctx, box) {
                final h = math.max(320.0, box.maxHeight);
                final size = math.min(
                    410.0,
                    math.min(box.maxWidth * (wide ? .82 : .72),
                        math.min(h * .52, h - 164)));
                final main = (size * .25).clamp(56.0, 76.0);
                final side = main * .76;
                final time = SizedBox(
                    width: size * .72,
                    height: size * .235,
                    child: Center(
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(clock.label,
                                style: TextStyle(
                                    color: ink,
                                    fontSize: size * .17,
                                    height: 1,
                                    fontWeight: FontWeight.w400,
                                    letterSpacing: -size * .005,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ])))));
                final ring = SizedBox.square(
                    key: const ValueKey('focusRing'),
                    dimension: size,
                    child: Stack(alignment: Alignment.center, children: [
                      Positioned.fill(
                          child: _ProgressRing(
                              clock: clock,
                              blue: blue,
                              track: dark
                                  ? const Color(0xff343945)
                                  : const Color(0xffe5e7ee))),
                      active ? time : durationMenu(context, time),
                      if (active && !clock.running)
                        Align(
                            alignment: const Alignment(0, .32),
                            child: Text(tr('已暂停', 'Paused'),
                                style: TextStyle(
                                    color: muted,
                                    fontSize: (size * .052).clamp(13.0, 17.0))))
                    ]));
                Widget small(String tip, IconData icon, VoidCallback? action,
                    {bool selected = false}) {
                  final color = selected
                      ? blue
                      : muted.withAlpha(action == null ? 100 : 175);
                  return IconButton.outlined(
                      tooltip: tip,
                      icon: Icon(icon),
                      onPressed: action,
                      style: IconButton.styleFrom(
                          fixedSize: Size.square(side),
                          minimumSize: Size.square(side),
                          padding: EdgeInsets.zero,
                          foregroundColor: color,
                          disabledForegroundColor: color,
                          side: BorderSide(color: color, width: 1.25)),
                      iconSize: side * .47);
                }

                return SingleChildScrollView(
                    child: SizedBox(
                        height: h,
                        width: box.maxWidth,
                        child: Column(children: [
                          const Spacer(flex: 5),
                          SizedBox(
                              height: 48,
                              child: Center(
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 24),
                                      child: selector))),
                          const Spacer(flex: 5),
                          if (android)
                            _SwipeStart(
                                onStart: active ? null : begin, child: ring)
                          else
                            ring,
                          const Spacer(flex: 8),
                          SizedBox(
                              key: const ValueKey('focusActions'),
                              width: math.min(box.maxWidth - 12, main * 3.32),
                              height: main,
                              child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    small(
                                        tr('音乐', 'Music'),
                                        clock.music
                                            ? Icons.music_note_rounded
                                            : Icons.music_off_rounded,
                                        clock.toggleMusic,
                                        selected: clock.music),
                                    IconButton.filled(
                                        tooltip: !active
                                            ? tr('开始', 'Start')
                                            : clock.running
                                                ? tr('暂停', 'Pause')
                                                : tr('继续', 'Resume'),
                                        onPressed:
                                            active ? clock.toggle : begin,
                                        iconSize: main * .61,
                                        style: IconButton.styleFrom(
                                            fixedSize: Size.square(main),
                                            padding: EdgeInsets.zero,
                                            backgroundColor: blue,
                                            foregroundColor: Colors.white),
                                        icon: Icon(clock.running
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded)),
                                    small(
                                        tr('重置', 'Reset'),
                                        Icons.stop_rounded,
                                        active
                                            ? () => resetSession(context)
                                            : null)
                                  ])),
                          const Spacer(flex: 8),
                        ])));
              }))
            ])));
      });
}

class _ProgressRing extends StatefulWidget {
  final FocusClock clock;
  final Color track, blue;
  const _ProgressRing(
      {required this.clock, required this.track, required this.blue});
  @override
  State<_ProgressRing> createState() => _ProgressRingState();
}

class _ProgressRingState extends State<_ProgressRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController pulse =
      AnimationController(vsync: this, duration: const Duration(seconds: 1));
  void sync() {
    if (widget.clock.running && !MediaQuery.disableAnimationsOf(context)) {
      if (!pulse.isAnimating) pulse.repeat();
    } else {
      pulse.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(_ProgressRing old) {
    super.didUpdateWidget(old);
    sync();
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: CustomPaint(
          painter: _Arc(widget.clock, widget.track, widget.blue, pulse)));
}

class _Arc extends CustomPainter {
  final FocusClock clock;
  final Color track, blue;
  final double progress;
  _Arc(this.clock, this.track, this.blue, Listenable pulse)
      : progress = clock.progress,
        super(repaint: pulse);
  @override
  void paint(Canvas canvas, Size size) {
    final width = (size.width * .011).clamp(2.5, 4.0);
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = track
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(rect, paint);
    canvas.drawArc(
        rect,
        -math.pi / 2,
        math.max(.0001, math.pi * 2 * clock.sample()),
        false,
        paint..color = blue);
  }

  @override
  bool shouldRepaint(_Arc old) =>
      old.track != track ||
      old.blue != blue ||
      old.progress != progress ||
      old.clock != clock;
}

class _SwipeStart extends StatefulWidget {
  const _SwipeStart({required this.onStart, required this.child});
  final VoidCallback? onStart;
  final Widget child;
  @override
  State<_SwipeStart> createState() => _SwipeStartState();
}

class _SwipeStartState extends State<_SwipeStart> {
  double dy = 0;
  @override
  Widget build(BuildContext context) {
    final start = widget.onStart;
    return Semantics(
        hint:
            start == null ? null : tr('向上滑动开始专注', 'Swipe up to start focusing'),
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
