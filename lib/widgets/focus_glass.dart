import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// OnSchedule's Blender glass, with continuous projected sand surfaces.
/// The timer owns the timebase. The short 3D flip uses its own unscaled clock.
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
  late final AnimationController turn =
      AnimationController(vsync: this, duration: widget.flipDuration);
  late final AnimationController stream = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));
  bool reduced = false;
  bool turning = false;
  ui.Image? shell, body, reflection;
  late final ui.Image dust;
  ui.Image? frame;
  ui.Codec? decoder;
  ByteData? packed;
  int shown = -1;
  bool reading = false;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    dust = _quartz();
    turn.addListener(_advance);
    turn.addStatusListener((status) {
      if (status == AnimationStatus.completed && turning) {
        _releaseTurn();
        setState(() => turning = false);
        _sync();
      }
    });
    _prepare();
  }

  // Bake the grain field once. Its scale stays fixed even as the pile grows.
  static ui.Image _quartz() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final rng = math.Random(1107);
    final paint = Paint();
    for (var i = 0; i < 8000; i++) {
      final q = rng.nextDouble();
      paint.color = q < .44
          ? const Color(0x3d472209)
          : q < .963
              ? const Color(0x42fff1c3)
              : const Color(0xbefff9e8);
      final x = rng.nextDouble() * 184, y = rng.nextDouble() * 64;
      c.drawOval(
          Rect.fromCenter(
              center: Offset(x, y),
              width: .6 + rng.nextDouble() * 1.13,
              height: .52 + .8 * rng.nextDouble()),
          paint);
    }
    final pic = rec.endRecording();
    final tile = pic.toImageSync(184, 64);
    pic.dispose();
    return tile;
  }

  Future<void> _prepare() async {
    try {
      for (final name in ['glass_empty', 'glass_body', 'glass_reflection']) {
        final data = await rootBundle.load('assets/$name.webp');
        if (!mounted) return;
        final c = await ui.instantiateImageCodec(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        try {
          final image = (await c.getNextFrame()).image;
          if (!mounted) {
            image.dispose();
            return;
          }
          setState(() {
            if (name == 'glass_empty') {
              shell = image;
            } else if (name == 'glass_body') {
              body = image;
            } else {
              reflection = image;
            }
          });
        } finally {
          c.dispose();
        }
      }
      packed = await rootBundle.load('assets/glass_turn.webp');
      if (mounted && turning) _advance();
    } catch (e) {
      debugPrint('Loading the hourglass failed: $e');
    }
  }

  void _retire(ui.Image? image) {
    if (image != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        image.dispose();
      });
    }
  }

  void _releaseTurn() {
    generation++;
    if (!reading) decoder?.dispose();
    decoder = null;
    shown = -1;
    _retire(frame);
    frame = null;
  }

  Future<void> _advance() async {
    final data = packed;
    if (!mounted || !turning || reading || data == null || turn.value >= 1) {
      return;
    }
    final index = (turn.value * 39).round();
    if (shown >= index) return;
    final token = generation;
    reading = true;
    ui.Codec? c = decoder;
    try {
      c ??= await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      if (token != generation || !mounted) return;
      decoder = c;
      while (shown < index) {
        final next = (await c.getNextFrame()).image;
        if (token != generation || !mounted) {
          next.dispose();
          return;
        }
        shown++;
        if (shown == index) {
          _retire(frame);
          setState(() => frame = next);
        } else {
          next.dispose();
        }
      }
    } catch (e) {
      debugPrint('Decoding the hourglass flip failed: $e');
      if (mounted && token == generation) packed = null;
    } finally {
      reading = false;
      if (token != generation || !mounted) c?.dispose();
      if (mounted && turning && token != generation) _advance();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced && turning) {
      turn.stop();
      turning = false;
      _releaseTurn();
    }
    _sync();
  }

  @override
  void didUpdateWidget(FocusGlass old) {
    super.didUpdateWidget(old);
    if (!widget.started) {
      if (turning) {
        turn.stop();
        turning = false;
        _releaseTurn();
      }
      if (stream.value != 0) stream.value = 0;
    } else if (!reduced &&
        (widget.turns != old.turns || (!old.started && widget.progress == 0))) {
      _releaseTurn();
      turning = true;
      turn.duration = widget.flipDuration;
      turn.forward(from: 0);
    }
    _sync();
  }

  void _sync() {
    if (widget.started && widget.flowing && !reduced && !turning) {
      if (!stream.isAnimating) stream.repeat();
    } else {
      stream.stop();
    }
  }

  @override
  void dispose() {
    generation++;
    if (!reading) decoder?.dispose();
    frame?.dispose();
    shell?.dispose();
    body?.dispose();
    reflection?.dispose();
    dust.dispose();
    turn.dispose();
    stream.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.started;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = widget.progress.clamp(0.0, 1.0).toDouble();
    final active = on && widget.flowing && !reduced;
    Widget display;
    if (turning && frame != null) {
      display = RawImage(
          image: frame,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium);
    } else if (on &&
        !turning &&
        shell != null &&
        body != null &&
        reflection != null) {
      display = CustomPaint(
          painter: _SandPainter(shell!, body!, reflection!, dust, stream, p,
              active ? widget.sample : null));
    } else {
      display = Image.asset('assets/idle.webp',
          fit: BoxFit.contain, filterQuality: FilterQuality.medium);
    }
    return Semantics(
        label: widget.label,
        value: '${(100 * p).round()}%',
        child: RepaintBoundary(
            child: CustomPaint(
                painter: turning ? null : _GroundShadow(dark),
                child:
                    ExcludeSemantics(child: SizedBox.expand(child: display)))));
  }
}

// Computed from the 3.8.12 glass profile, camera and cumulative bulb volume.
// Each ring holds projected radius, screen y and projected ellipse depth.
// Knots are uniform in cube-root volume; position is interpolated, never rounded.
const _upper = <(double, double, double)>[
  (3.045, 253.851, 0.424),
  (3.087, 253.006, 0.428),
  (4.301, 248.495, 0.587),
  (6.899, 243.419, 0.926),
  (9.709, 239.093, 1.282),
  (12.727, 234.954, 1.656),
  (15.663, 231.191, 2.009),
  (18.566, 227.615, 2.350),
  (21.550, 224.038, 2.691),
  (24.428, 220.649, 3.010),
  (27.336, 217.259, 3.324),
  (30.097, 214.057, 3.614),
  (33.021, 210.665, 3.911),
  (35.775, 207.462, 4.182),
  (38.673, 204.068, 4.458),
  (41.383, 200.862, 4.707),
  (44.216, 197.467, 4.957),
  (46.851, 194.258, 5.180),
  (49.591, 190.860, 5.402),
  (52.119, 187.649, 5.597),
  (54.734, 184.247, 5.788),
  (57.274, 180.844, 5.963),
  (59.728, 177.439, 6.121),
  (62.095, 174.032, 6.262),
  (64.490, 170.433, 6.392),
  (66.643, 167.021, 6.497),
  (68.795, 163.418, 6.587),
  (70.813, 159.811, 6.658),
  (72.774, 156.012, 6.710),
  (74.553, 152.209, 6.738),
  (76.140, 148.403, 6.742),
  (77.646, 144.212, 6.719),
  (78.826, 140.208, 6.670),
  (79.806, 135.817, 6.584),
  (80.426, 131.421, 6.466),
  (80.642, 126.637, 6.298),
  (80.524, 121.657, 6.096),
  (80.116, 116.288, 5.859),
  (79.365, 110.721, 5.591),
  (78.105, 104.572, 5.272),
  (76.065, 97.646, 4.882),
];
const _bottom = <(double, double, double)>[
  (33.402, 443.858, 7.696),
  (33.795, 443.770, 7.785),
  (33.795, 443.770, 7.785),
  (34.582, 443.593, 7.963),
  (35.283, 443.415, 8.122),
  (36.636, 443.060, 8.427),
  (38.456, 442.525, 8.836),
  (40.097, 441.990, 9.202),
  (42.072, 441.276, 9.641),
  (44.268, 440.381, 10.126),
  (46.611, 439.305, 10.637),
  (48.697, 438.227, 11.088),
  (50.900, 436.968, 11.559),
  (53.143, 435.527, 12.032),
  (55.174, 434.084, 12.453),
  (57.023, 432.639, 12.831),
  (58.916, 431.011, 13.211),
  (60.834, 429.201, 13.588),
  (62.570, 427.388, 13.921),
  (64.311, 425.391, 14.247),
  (66.034, 423.211, 14.560),
  (67.592, 421.027, 14.832),
  (69.112, 418.659, 15.087),
  (70.484, 416.289, 15.307),
  (71.813, 413.733, 15.507),
  (73.078, 410.991, 15.684),
  (74.261, 408.063, 15.833),
  (75.291, 405.131, 15.947),
  (76.235, 402.012, 16.033),
  (77.075, 398.706, 16.087),
  (77.765, 395.396, 16.108),
  (78.367, 391.714, 16.094),
  (78.825, 387.843, 16.041),
  (79.126, 383.783, 15.948),
  (79.258, 379.533, 15.813),
  (79.075, 374.905, 15.601),
  (78.395, 370.082, 15.285),
  (77.112, 364.691, 14.836),
  (75.194, 358.918, 14.258),
  (72.337, 352.201, 13.483),
  (68.480, 344.726, 12.518),
];
typedef _Ring = (double, double, double);
_Ring _section(List<_Ring> curve, double amount) {
  final u = math.pow(amount.clamp(0.0, 1.0), 1 / 3) * (curve.length - 1);
  final i = math.min(curve.length - 2, u.floor());
  final f = u - i;
  final a = curve[i], b = curve[i + 1];
  return (
    a.$1 + (b.$1 - a.$1) * f,
    a.$2 + (b.$2 - a.$2) * f,
    a.$3 + (b.$3 - a.$3) * f
  );
}

/// Values are in a centered 512px square; smaller y means higher.
class SandLevels {
  final double upperY, lowerY, upperR, lowerR, upperDepth, lowerDepth, tip;
  const SandLevels._(this.upperY, this.lowerY, this.upperR, this.lowerR,
      this.upperDepth, this.lowerDepth, this.tip);
  factory SandLevels.at(double progress) {
    final p = progress.clamp(0.0, 1.0).toDouble();
    // Smooth out the final trickle through the narrow throat.
    final rem = 1 - p;
    final v =
        rem < .08 ? rem * math.pow(rem / .08, 2) * (3 - 2 * rem / .08) : rem;
    final top = _section(_upper, v.toDouble());
    final base = _section(_bottom, p);
    // Grains hit the center first and spread out before reaching the sidewall.
    final grow = math.sqrt((p / .028).clamp(0.0, 1.0));
    final peak = 34 * (1 - math.exp(-p * 9)) * (1 - p);
    return SandLevels._(top.$2, base.$2, top.$1, base.$1 * grow, top.$3,
        base.$3 * grow, base.$2 - peak);
  }
}

class _SandPainter extends CustomPainter {
  final ui.Image empty, full, reflection, dust;
  final Animation<double> time;
  final double progress;
  final double Function()? sample;
  _SandPainter(this.empty, this.full, this.reflection, this.dust, this.time,
      this.progress, this.sample)
      : super(repaint: sample == null ? null : time);

  static const square = Rect.fromLTWH(0, 0, 512, 512);
  @override
  void paint(Canvas c, Size s) {
    final p = (sample?.call() ?? progress).clamp(0.0, 1.0).toDouble();
    final level = SandLevels.at(p);
    final dim = math.min(s.width, s.height);
    c.save();
    c.translate((s.width - dim) / 2, (s.height - dim) / 2);
    c.scale(dim / 512);
    c.saveLayer(square, Paint());
    final imagePaint = Paint()
      ..filterQuality = FilterQuality.medium
      ..blendMode = BlendMode.src;
    c.drawImageRect(empty, square, square, imagePaint);
    void fill(double y, double end, double r, double depth, bool lower) {
      if (r < .01 || y >= end) return;
      c.save();
      c.clipRect(Rect.fromLTRB(168, y, 344, end));
      if (lower && p < .08) {
        // The first small pile only occupies the center of the curved base.
        final spread = math.max(0.0, (p - .028) / .052);
        c.clipPath(Path()
          ..addOval(Rect.fromCenter(
              center: Offset(256, y),
              width: 2 * (r + 55 * spread),
              height: 2 * (depth + 110 * spread))));
      }
      c.drawImageRect(full, square, square, imagePaint);
      c.restore();
      final surface = Rect.fromCenter(
          center: Offset(256, y), width: r * 2, height: depth * 2);
      final peak = lower ? level.tip : y;
      final top = Path()..addOval(surface);
      if (lower && peak < y - depth) {
        final reach = r *
            math.sqrt(
                math.max(0, 1 - depth * depth / ((y - peak) * (y - peak))));
        final touch = y - depth * depth / (y - peak);
        top.fillType = PathFillType.nonZero;
        top.moveTo(256 - reach, touch);
        top.lineTo(254, peak + .4);
        top.quadraticBezierTo(256, peak - .35, 258, peak + .4);
        top.lineTo(256 + reach, touch);
        top.close();
      }
      final bounds = top.getBounds();
      c.save();
      c.clipPath(top);
      final bed = Paint()
        ..shader = LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: lower
                    ? const [
                        Color(0xffffe6be),
                        Color(0xffedc38a),
                        Color(0xffce934d)
                      ]
                    : const [
                        Color(0xffa4622d),
                        Color(0xffcb8d47),
                        Color(0xffe4ad64),
                        Color(0xffb46e32)
                      ])
            .createShader(bounds);
      c.drawRect(bounds, bed);
      if (lower) {
        // Light-facing slope, warm penumbra and reflected light on the far edge.
        final k = ((y - peak) / 20).clamp(0.0, 1.0);
        c.drawRect(
            bounds,
            Paint()
              ..color = Color.fromRGBO(255, 255, 255, k)
              ..shader = ui.Gradient.sweep(Offset(256, peak), const [
                Color(0xffdd9f53),
                Color(0xffbd7a34),
                Color(0xffde9d4b),
                Color(0xffefba6e),
                Color(0xffffdda0),
                Color(0xfff5c980),
                Color(0xffdd9f53)
              ], const [
                0,
                .069,
                .17,
                .27,
                .415,
                .6,
                1
              ]));
      } else {
        // The vent draws a shallow funnel as sand runs through the neck.
        c.save();
        c.translate(256, y);
        c.scale(1, depth / r);
        final mouth = r * .49;
        c.drawCircle(
            Offset.zero,
            mouth,
            Paint()
              ..shader = ui.Gradient.radial(Offset.zero, mouth, const [
                Color(0xba703813),
                Color(0x98945520),
                Color(0x00ac6926)
              ], const [
                0,
                .25,
                1
              ]));
        c.restore();
      }
      // The glass remains in front of the moving surface, so the light strips
      // cross the fill line without a break.
      final overlay = Paint()..filterQuality = FilterQuality.low;
      c.drawImage(dust, Offset(164, y - 40), overlay);
      c.drawImageRect(reflection, square, square, overlay);
      c.restore();
    }

    if (p < 1) {
      fill(level.upperY, 253.88, level.upperR, level.upperDepth, false);
    }
    if (p > 0) fill(level.lowerY, 454, level.lowerR, level.lowerDepth, true);
    if (sample != null && p < 1) {
      final phase = time.value;
      final floor = level.tip;
      final run = (floor - 253.5).clamp(0.0, 192.0);
      final stream = Paint()..strokeCap = StrokeCap.round;
      stream
        ..strokeWidth = 2.45
        ..shader = ui.Gradient.linear(
            const Offset(254.8, 0),
            const Offset(257.2, 0),
            const [Color(0xb5b6752f), Color(0xfafad995), Color(0xdaaf641e)],
            const [0, .46, 1]);
      c.drawLine(const Offset(256, 252.8), Offset(256, floor), stream);
      stream.shader = null;
      for (int i = 0; i < 62; i++) {
        final f = (i * .618034 + phase * (3 + i % 2)) % 1;
        final x =
            256 + math.sin(i * 4.7 + phase * math.pi * 2) * (.75 + f * .93);
        stream.color = i % 4 == 0
            ? const Color(0xfdfef0c1)
            : i.isEven
                ? const Color(0xd9b16a21)
                : const Color(0xffecc078);
        c.drawCircle(Offset(x, 253.5 + run * f * (.40 + .60 * f)),
            .48 + (i % 4) * .12, stream);
      }
      // Tiny grains bounce close to the point of impact, then settle.
      for (int i = 0; i < 13; i++) {
        final f = (i * .618034 + phase * (5 + i % 3)) % 1;
        final dx = (i.isEven ? 1 : -1) * f * (3 + i % 8);
        final dy = (floor < level.lowerY ? .32 : 0) * dx.abs() -
            (2 + i % 4) * 4 * f * (1 - f);
        stream.color =
            i % 3 == 0 ? const Color(0xd1ffe5a1) : const Color(0xbcbe7628);
        c.drawCircle(Offset(256 + dx, floor + dy), .6 + i % 3 * .145, stream);
      }
    }
    c.restore();
    c.restore();
  }

  @override
  bool shouldRepaint(_SandPainter old) =>
      old.empty != empty ||
      old.full != full ||
      old.reflection != reflection ||
      old.dust != dust ||
      old.progress != progress ||
      old.sample != sample ||
      old.time != time;
}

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
