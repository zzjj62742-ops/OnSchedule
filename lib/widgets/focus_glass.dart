import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Replacement for the FocusGlass slot in OnSchedule 3.8.10.
/// Both platforms use the approved in-plane flip. The app owns the timer.
class FocusGlass extends StatefulWidget {
  final double progress;
  final double Function() sample;
  final bool flowing, started, forwardFlip;
  final int turns;
  final String label;
  final Duration flipDuration;
  const FocusGlass(
      {super.key,
      required this.progress,
      required this.sample,
      required this.flowing,
      required this.started,
      required this.turns,
      this.forwardFlip = false,
      this.label = '沙漏',
      this.flipDuration = const Duration(milliseconds: 780)});
  @override
  State<FocusGlass> createState() => _FocusGlassState();
}

class _FocusGlassState extends State<FocusGlass>
    with SingleTickerProviderStateMixin {
  late final AnimationController clock =
      AnimationController(vsync: this, duration: widget.flipDuration);
  bool flipping = false;
  bool reduced = false;
  @override
  void initState() {
    super.initState();
    clock.addStatusListener((s) {
      if (s == AnimationStatus.completed && flipping) {
        setState(() => flipping = false);
        _sync();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(FocusGlass old) {
    super.didUpdateWidget(old);
    final turn = widget.turns != old.turns ||
        (!old.started && widget.started && widget.progress == 0);
    if (turn && widget.started && !reduced) {
      flipping = true;
      clock.stop();
      clock.duration = widget.flipDuration;
      clock.forward(from: 0);
    }
    _sync();
  }

  void _sync() {
    if (!widget.started || reduced) {
      clock.stop();
      flipping = false;
    } else if (!flipping) {
      if (widget.flowing && !clock.isAnimating) {
        clock.duration = const Duration(seconds: 3);
        if (clock.value >= 1) clock.value = 0;
        clock.repeat();
      } else if (!widget.flowing && clock.isAnimating) {
        clock.stop();
      }
    }
    if (!widget.started && clock.value != 0) clock.value = 0;
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mobile = widget.forwardFlip;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final f = widget.progress.clamp(0.0, 1.0).toDouble();
    final layer = !widget.started
        ? Image.asset('assets/idle.webp',
            fit: BoxFit.contain, filterQuality: FilterQuality.medium)
        : _Clip(
            key: ValueKey((widget.turns, flipping)),
            name: flipping ? 'flip' : 'flow',
            clock: clock,
            frozen: reduced,
            frames: flipping ? 20 : 72);
    return Semantics(
        label: widget.label,
        value: '${(100 * f).round()}%',
        child: RepaintBoundary(
            child: CustomPaint(
                painter: _Atmosphere(f, mobile, dark, clock,
                    widget.flowing && !reduced ? widget.sample : null),
                child: Center(
                    child: FractionallySizedBox(
                        widthFactor: mobile ? .992 : .868,
                        heightFactor: mobile ? .992 : .868,
                        child: ExcludeSemantics(child: layer))))));
  }
}

/// Stream composited WebP frames in order. No list of 72 decoded images.
class _Clip extends StatefulWidget {
  final String name;
  final AnimationController clock;
  final bool frozen;
  final int frames;
  const _Clip(
      {super.key,
      required this.name,
      required this.clock,
      required this.frozen,
      required this.frames});
  @override
  State<_Clip> createState() => _ClipState();
}

class _ClipState extends State<_Clip> {
  ui.Codec? codec;
  ui.Image? visible;
  int shown = -1;
  bool reading = false, failed = false;
  int get target => widget.frozen
      ? 0
      : math.min(
          widget.frames - 1, (widget.clock.value * widget.frames).floor());
  @override
  void initState() {
    super.initState();
    widget.clock.addListener(_tick);
    _open();
  }

  Future<void> _open() async {
    try {
      final data = await rootBundle.load('assets/${widget.name}.webp');
      final c = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      if (!mounted) {
        c.dispose();
        return;
      }
      if (c.frameCount != widget.frames) {
        c.dispose();
        throw StateError('Unexpected frame count');
      }
      codec = c;
      _tick();
    } catch (e) {
      _error(e);
    }
  }

  void _error(Object e) {
    if (!mounted) return;
    debugPrint('FocusGlass: $e');
    setState(() => failed = true);
  }

  @override
  void didUpdateWidget(_Clip old) {
    super.didUpdateWidget(old);
    _tick();
  }

  Future<void> _tick() async {
    final c = codec;
    if (reading || failed || c == null || shown == target) return;
    reading = true;
    try {
      // An animated WebP stores delta frames. Decode skipped frames too,
      // but cap synchronous catch-up per tick so resuming from background
      // never stalls the UI thread.
      final goal = target;
      int steps = 0;
      while (mounted && shown != goal && steps < 12) {
        final frame = await c.getNextFrame();
        if (!mounted) {
          frame.image.dispose();
          break;
        }
        shown = (shown + 1) % widget.frames;
        steps++;
        if (shown == goal || steps == 12) {
          final prev = visible;
          setState(() => visible = frame.image);
          if (prev != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              prev.dispose();
            });
          }
        } else {
          frame.image.dispose();
        }
      }
    } catch (e) {
      _error(e);
    } finally {
      reading = false;
      if (!mounted) {
        c.dispose();
      } else if (!failed && shown != target) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _tick();
        });
      }
    }
  }

  @override
  void dispose() {
    widget.clock.removeListener(_tick);
    if (!reading) codec?.dispose();
    visible?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (visible == null || failed) {
      return Image.asset(
          widget.name == 'flip' ? 'assets/idle.webp' : 'assets/ready.webp',
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium);
    }
    return RawImage(
        image: visible,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium);
  }
}

class _Atmosphere extends CustomPainter {
  _Atmosphere(
      this.p, this.mobile, this.dark, Animation<double> animation, this.sample)
      : super(repaint: sample == null || mobile ? null : animation);
  final double Function()? sample;
  final double p;
  final bool mobile, dark;

  @override
  void paint(Canvas c, Size s) {
    final k = math.min(s.width, s.height) / (mobile ? 320 : 340);
    c.save();
    c.translate(s.width / 2, s.height / 2);
    c.scale(k);
    final gold = dark ? const Color(0xFFEFB95E) : const Color(0xFFF1B64D);
    if (!mobile) {
      const center = Offset(0, 10);
      c.drawCircle(
          center,
          145,
          Paint()
            ..shader = RadialGradient(
                    colors: [gold.withAlpha(dark ? 22 : 20), gold.withAlpha(0)])
                .createShader(Rect.fromCircle(center: center, radius: 145)));
      c.drawCircle(
          Offset.zero,
          152,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..color = dark ? const Color(0x1AFFFFFF) : const Color(0x242A385C));
      final elapsed = (sample?.call() ?? p).clamp(0.0, 1.0).toDouble();
      if (elapsed > 0) {
        c.drawArc(
            const Rect.fromLTWH(-152, -152, 304, 304),
            -math.pi / 2,
            2 * math.pi * elapsed,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 2.4
              ..color = gold.withAlpha(dark ? 230 : 220));
      }
    }
    // Keep the ground shadow separate from the PNG so it never rotates.
    c.translate(-5, mobile ? 133 : 124);
    c.scale(1, .114);
    final area = Rect.fromCircle(center: Offset.zero, radius: mobile ? 85 : 78);
    c.drawOval(
        area,
        Paint()
          ..shader = RadialGradient(colors: [
            dark ? const Color(0x73000000) : const Color(0x3829314B),
            const Color(0x0029314B)
          ]).createShader(area));
    c.restore();
  }

  @override
  bool shouldRepaint(_Atmosphere old) =>
      old.p != p ||
      old.mobile != mobile ||
      old.dark != dark ||
      (old.sample == null) != (sample == null);
}
