// Glass contour adapted from Playpool Studios' hourglass_widget (MIT).
// See assets/licenses/hourglass_widget.txt for the upstream revision and license.
import 'dart:math' as math;
import 'package:flutter/material.dart';

class FocusGlass extends StatefulWidget {
  final double progress;
  final double Function() sample;
  final bool flowing, started, rest;
  final int turns;
  const FocusGlass(
      {super.key,
      required this.progress,
      required this.sample,
      required this.flowing,
      required this.started,
      required this.rest,
      required this.turns});

  @override
  State<FocusGlass> createState() => _FocusGlassState();
}

class _FocusGlassState extends State<FocusGlass> with TickerProviderStateMixin {
  late final flip = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
      value: widget.started ? 1 : 0);
  late final flow = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));
  @override
  void initState() {
    super.initState();
    if (widget.flowing) flow.repeat();
  }

  @override
  void didUpdateWidget(FocusGlass oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.turns != oldWidget.turns) {
      flip.forward(from: 0);
    } else if (!widget.started) {
      flip.value = 0;
    } else if (!flip.isAnimating) {
      flip.value = 1;
    }
    if (widget.flowing != oldWidget.flowing) {
      if (widget.flowing) {
        flow.repeat();
      } else {
        flow.stop();
      }
    }
  }

  @override
  void dispose() {
    flip.dispose();
    flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
        child: Semantics(
            label: '沙漏',
            value: '已完成 ${(100 * widget.progress).round()}%',
            child: CustomPaint(
                painter: _GlassPainter(
                    flip,
                    flow,
                    widget.progress,
                    widget.started,
                    widget.rest,
                    dark,
                    reduce,
                    widget.sample))));
  }
}

class _GlassPainter extends CustomPainter {
  final Animation<double> flip, flow;
  final double progress;
  final bool started, rest, dark, reduce;
  final double Function() sample;
  _GlassPainter(this.flip, this.flow, this.progress, this.started, this.rest,
      this.dark, this.reduce, this.sample)
      : super(repaint: reduce ? null : Listenable.merge([flip, flow]));

  // The original two circular chambers, mirrored around a narrower throat.
  static Path contour(Size size) {
    final hourglassCurve = size.height * .5;
    final hourglassInset = size.width / 10;
    final outline = Path();
    outline.moveTo(hourglassInset, 11);
    outline.lineTo(size.width - hourglassInset, 11);
    outline.arcToPoint(Offset(size.width * .57, size.height * .45),
        radius: Radius.circular(hourglassCurve), clockwise: true);
    outline.arcToPoint(Offset(size.width * .57, size.height * .55),
        radius: const Radius.circular(16), clockwise: false);
    outline.arcToPoint(Offset(size.width - hourglassInset, size.height - 11),
        radius: Radius.circular(hourglassCurve), clockwise: true);
    outline.lineTo(hourglassInset, size.height - 11);
    outline.arcToPoint(Offset(size.width * .43, size.height * .55),
        radius: Radius.circular(hourglassCurve), clockwise: true);
    outline.arcToPoint(Offset(size.width * .43, size.height * .45),
        radius: const Radius.circular(16), clockwise: false);
    outline.arcToPoint(Offset(hourglassInset, 11),
        radius: Radius.circular(hourglassCurve), clockwise: true);
    return outline..close();
  }

  static final bowl = contour(const Size(180, 260));
  static final _random = math.Random(7);
  static final grains = List.generate(
      920,
      (_) => Offset(
          10 + _random.nextDouble() * 160, 10 + _random.nextDouble() * 240));
  @override
  void paint(Canvas canvas, Size size) {
    final elapsed = reduce ? progress : sample();
    final scale = math.min(size.width, size.height) / 360;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    final ink = dark ? const Color(0xffa7baff) : const Color(0xff5369ad);
    final accent = rest ? const Color(0xff20b9a1) : const Color(0xfff2a335);
    final glow = Paint()
      ..shader = RadialGradient(
              colors: [ink.withAlpha(dark ? 32 : 26), ink.withAlpha(0)])
          .createShader(const Rect.fromLTWH(-180, -180, 360, 360));
    canvas.drawCircle(Offset.zero, 180, glow);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ink.withAlpha(36);
    canvas.drawCircle(Offset.zero, 156, ring);
    canvas.drawArc(
        const Rect.fromLTWH(-156, -156, 312, 312),
        -math.pi / 2,
        2 * math.pi * elapsed,
        false,
        ring
          ..color = ink.withAlpha(155)
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round);
    for (final pt in [
      const Offset(-132, -83),
      const Offset(138, 73),
      const Offset(124, -99),
      const Offset(-144, 54)
    ]) {
      final r = pt.dx.abs() > 135 ? 3.0 : 5.5;
      final star = Path()..moveTo(pt.dx, pt.dy - r * 1.45);
      for (int i = 1; i < 8; i++) {
        final angle = math.pi * i / 4;
        final rad = i.isEven ? r : r * .32;
        star.lineTo(pt.dx + math.sin(angle) * rad,
            pt.dy - math.cos(angle) * rad * 1.45);
      }
      canvas.drawPath(star..close(),
          Paint()..color = (pt.dx.abs() > 135 ? ink : accent).withAlpha(200));
    }
    canvas.drawOval(
        const Rect.fromLTWH(-89, 131, 178, 10),
        Paint()
          ..color = ink.withAlpha(60)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    final turn = reduce
        ? (started ? 1.0 : 0.0)
        : Curves.easeInOutCubic.transform(flip.value);
    canvas.rotate((turn - 1) * math.pi);
    canvas.translate(-90, -130);
    final glass = Paint()
      ..shader = LinearGradient(colors: [
        ink.withAlpha(88),
        Colors.white.withAlpha(dark ? 38 : 200),
        Colors.white.withAlpha(dark ? 13 : 88),
        ink.withAlpha(66)
      ], stops: const [
        0,
        .18,
        .68,
        1
      ]).createShader(const Rect.fromLTWH(14, 0, 152, 260));
    canvas.drawPath(bowl, glass);
    canvas.save();
    canvas.clipPath(bowl);
    final amount = elapsed.clamp(0.0, 1.0);
    final sand = Paint()
      ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: rest
                  ? const [
                      Color(0xff98efcf),
                      Color(0xff20af9f),
                      Color(0xff087c82)
                    ]
                  : const [
                      Color(0xffffdb87),
                      Color(0xffffb53e),
                      Color(0xffe88923)
                    ])
          .createShader(const Rect.fromLTWH(0, 20, 180, 236));
    final surface = 130 - 103 * math.sqrt(1 - amount);
    final floor = 249 - 77 * (1 - math.sqrt(1 - amount));
    final pile = math.min(26.0, math.sqrt(amount) * 85);
    final top = Path()
      ..moveTo(0, surface)
      ..quadraticBezierTo(90, surface + 7, 180, surface)
      ..lineTo(180, 132)
      ..lineTo(0, 132)
      ..close();
    final bottom = Path()
      ..moveTo(0, floor)
      ..cubicTo(58, floor, 77, floor - pile, 90, floor - pile)
      ..cubicTo(103, floor - pile, 122, floor, 180, floor)
      ..lineTo(180, 260)
      ..lineTo(0, 260)
      ..close();
    if (amount < 1) canvas.drawPath(top, sand);
    if (amount > 0) canvas.drawPath(bottom, sand);
    final dust = Paint();
    for (final p in grains) {
      if ((p.dy > surface + 4 && p.dy < 130) ||
          p.dy > floor - pile * (1 - (p.dx - 90).abs() / 75)) {
        canvas.drawCircle(
            p,
            .75,
            dust
              ..color = p.dx.floor().isEven ? Colors.white38 : Colors.black12);
      }
    }
    if (started && turn > .985 && amount < 1) {
      final length = floor - pile - 129;
      canvas.drawLine(
          const Offset(90, 128),
          Offset(90, floor - pile + 1),
          Paint()
            ..strokeWidth = 1.25
            ..color = accent.withAlpha(155));
      for (int i = 0; i < 32; i++) {
        final age = (i / 32 + flow.value * 3) % 1;
        canvas.drawCircle(
            Offset(90 + math.sin(i * 12.3) * (.7 + age * 1.4),
                129 + length * age * age),
            .6 + (i % 3) * .23,
            dust
              ..color =
                  i.isEven ? accent : Color.lerp(accent, Colors.white, .45)!);
      }
    }
    final shine = Paint()
      ..color = Colors.white.withAlpha(dark ? 105 : 195)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 2; i++) {
      canvas.drawPath(
          Path()
            ..moveTo(31, 32)
            ..quadraticBezierTo(31, 60, 46, 80),
          shine);
      canvas.drawCircle(const Offset(53, 89), 2, Paint()..color = shine.color);
      canvas.translate(180, 260);
      canvas.rotate(math.pi);
    }
    canvas.restore();
    canvas.drawPath(
        bowl,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..color = ink.withAlpha(190));
    for (int i = 0; i < 2; i++) {
      const rim = Rect.fromLTWH(4, 2, 172, 17);
      canvas.drawRRect(
          RRect.fromRectAndRadius(rim, const Radius.circular(8)),
          Paint()
            ..shader = const LinearGradient(colors: [
              Color(0xff303e76),
              Color(0xff728bce),
              Color(0xff415595),
              Color(0xff283567)
            ], stops: [
              0,
              .26,
              .64,
              1
            ]).createShader(rim));
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(17, 17, 146, 4), const Radius.circular(2)),
          Paint()..color = accent);
      canvas.drawLine(
          const Offset(14, 6),
          const Offset(161, 6),
          Paint()
            ..color = Colors.white30
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round);
      canvas.translate(180, 260);
      canvas.rotate(math.pi);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlassPainter old) =>
      progress != old.progress ||
      started != old.started ||
      dark != old.dark ||
      rest != old.rest ||
      reduce != old.reduce;
}
