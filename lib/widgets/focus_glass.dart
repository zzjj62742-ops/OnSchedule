import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Blender 5.3.1 Cycles OptiX hourglass for OnSchedule.
/// Displays 25 real ray-traced sand-drain stages (assets/drain.webp) synced
/// to timer progress, with zero outer ring or background tint circle.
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

class _FocusGlassState extends State<FocusGlass> with TickerProviderStateMixin {
  late final AnimationController flip = AnimationController(
      vsync: this,
      duration: widget.flipDuration,
      value: widget.started ? 1 : 0);
  late final AnimationController shimmer = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));

  bool reduced = false;

  @override
  void initState() {
    super.initState();
    if (widget.flowing) shimmer.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    _syncShimmer();
  }

  @override
  void didUpdateWidget(FocusGlass old) {
    super.didUpdateWidget(old);
    final shouldFlip = widget.turns != old.turns ||
        (!old.started && widget.started && widget.progress == 0);
    if (shouldFlip && widget.started && !reduced) {
      flip.duration = widget.flipDuration;
      flip.forward(from: 0);
    } else if (!widget.started) {
      flip.value = 0;
    } else if (!flip.isAnimating) {
      flip.value = 1;
    }
    _syncShimmer();
  }

  void _syncShimmer() {
    if (widget.flowing && !reduced && widget.progress < 1.0) {
      if (!shimmer.isAnimating) shimmer.repeat();
    } else if (shimmer.isAnimating) {
      shimmer.stop();
    }
  }

  @override
  void dispose() {
    flip.dispose();
    shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = widget.progress.clamp(0.0, 1.0).toDouble();
    final frameIndex = widget.started ? (p * 24).round().clamp(0, 24) : 0;

    return Semantics(
      label: widget.label,
      value: '${(100 * p).round()}%',
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _GroundShadow(dark),
          child: AnimatedBuilder(
            animation: flip,
            builder: (context, child) {
              final t = reduced
                  ? 1.0
                  : Curves.easeInOutCubic.transform(flip.value);
              return Transform.rotate(
                angle: widget.started ? (t - 1.0) * math.pi : 0.0,
                child: child,
              );
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                ExcludeSemantics(
                  child: !widget.started
                      ? Image.asset(
                          'assets/idle.webp',
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                        )
                      : _DrainFrame(
                          targetFrame: frameIndex,
                          fallback: 'assets/idle.webp',
                        ),
                ),
                if (widget.started && widget.flowing && p < 0.995 && !reduced)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _StreamShimmer(shimmer, p),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Streams real Blender sand-drain frames from assets/drain.webp (25 frames).
/// Keeps only one decoded ui.Image alive and disposes previous frames after paint.
class _DrainFrame extends StatefulWidget {
  final int targetFrame;
  final String fallback;
  const _DrainFrame({required this.targetFrame, required this.fallback});

  @override
  State<_DrainFrame> createState() => _DrainFrameState();
}

class _DrainFrameState extends State<_DrainFrame> {
  static const int _totalFrames = 25;
  ui.Codec? _codec;
  ui.Image? _visible;
  int _shown = -1;
  bool _reading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final data = await rootBundle.load('assets/drain.webp');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      if (!mounted) {
        codec.dispose();
        return;
      }
      if (codec.frameCount != _totalFrames) {
        codec.dispose();
        throw StateError('Unexpected drain.webp frame count: ${codec.frameCount}');
      }
      _codec = codec;
      _seek();
    } catch (e) {
      if (!mounted) return;
      debugPrint('FocusGlass drain.webp: $e');
      setState(() => _failed = true);
    }
  }

  @override
  void didUpdateWidget(_DrainFrame old) {
    super.didUpdateWidget(old);
    if (widget.targetFrame != old.targetFrame) {
      _seek();
    }
  }

  Future<void> _seek() async {
    final c = _codec;
    final goal = widget.targetFrame.clamp(0, _totalFrames - 1);
    if (_reading || _failed || c == null || _shown == goal) return;
    _reading = true;
    try {
      int steps = 0;
      while (mounted && _shown != goal && steps < 12) {
        final frame = await c.getNextFrame();
        if (!mounted) {
          frame.image.dispose();
          break;
        }
        _shown = (_shown + 1) % _totalFrames;
        steps++;
        if (_shown == goal || steps == 12) {
          final prev = _visible;
          setState(() => _visible = frame.image);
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
      if (!mounted) return;
      debugPrint('FocusGlass decode: $e');
      setState(() => _failed = true);
    } finally {
      _reading = false;
      if (!mounted) {
        c.dispose();
      } else if (!_failed && _shown != widget.targetFrame) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _seek();
        });
      }
    }
  }

  @override
  void dispose() {
    if (!_reading) _codec?.dispose();
    _visible?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_visible == null || _failed) {
      return Image.asset(
        widget.fallback,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      );
    }
    return RawImage(
      image: _visible,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}

/// Delicate falling sand shimmer inside the glass neck so motion stays alive
/// smoothly between the 25 real Blender drain keyframes.
class _StreamShimmer extends CustomPainter {
  final Animation<double> anim;
  final double progress;
  _StreamShimmer(this.anim, this.progress) : super(repaint: anim);

  @override
  void paint(Canvas canvas, Size size) {
    final dim = math.min(size.width, size.height);
    final cx = size.width / 2;
    final topY = size.height / 2 - dim * 0.012;
    // Lower dune tip rises smoothly with progress
    final bottomY = size.height / 2 + dim * (0.31 - progress * 0.14);
    final span = math.max(0.0, bottomY - topY);
    final p = Paint()..strokeCap = StrokeCap.round;

    for (int i = 0; i < 8; i++) {
      final age = (i / 8 + anim.value) % 1.0;
      final y = topY + span * age * age;
      final x = cx + math.sin(i * 7.1 + anim.value * 6.283) * (dim * 0.0022);
      p.color = const Color(0xfff5c97a).withAlpha((155 * (1 - age * 0.35)).round());
      canvas.drawCircle(Offset(x, y), math.max(0.8, dim * 0.0028), p);
    }
  }

  @override
  bool shouldRepaint(_StreamShimmer old) => old.progress != progress;
}

/// Subtle contact shadow underneath the walnut base (no outer ring or halo).
class _GroundShadow extends CustomPainter {
  const _GroundShadow(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = math.min(size.width, size.height);
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2 + dim * 0.445),
      width: dim * 0.50,
      height: dim * 0.055,
    );
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            dark ? const Color(0x70000000) : const Color(0x2829314B),
            const Color(0x0029314B),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GroundShadow old) => old.dark != dark;
}
