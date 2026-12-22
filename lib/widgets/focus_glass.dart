import 'package:onschedule/language.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';

class FocusGlass extends StatefulWidget {
  final double progress;
  final double Function() sample;
  final bool flowing, started;
  final int turns;
  const FocusGlass(
      {super.key,
      required this.progress,
      required this.sample,
      required this.flowing,
      required this.started,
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
            label: tr('沙漏', 'Hourglass'),
            value: tr('已完成 ${(100 * widget.progress).round()}%',
                '${(100 * widget.progress).round()}% complete'),
            child: CustomPaint(
                painter: _GlassPainter(flip, flow, widget.progress,
                    widget.started, dark, reduce, widget.sample))));
  }
}

class _GlassPainter extends CustomPainter {
  final Animation<double> flip, flow;
  final double progress;
  final bool started, dark, reduce;
  final double Function() sample;
  _GlassPainter(this.flip, this.flow, this.progress, this.started, this.dark,
      this.reduce, this.sample)
      : super(repaint: reduce ? null : Listenable.merge([flip, flow]));

  static final bowl = Path()
    ..moveTo(16, 18)
    ..lineTo(164, 18)
    ..cubicTo(172, 100, 99, 100, 99, 130)
    ..cubicTo(99, 160, 172, 160, 164, 242)
    ..lineTo(16, 242)
    ..cubicTo(8, 160, 81, 160, 81, 130)
    ..cubicTo(81, 100, 8, 100, 16, 18)
    ..close();

  static Path star(double x, double y, double r, {int points = 4}) {
    final path = Path();
    for (int i = 0; i < points * 2; i++) {
      final a = math.pi * i / points;
      final d = i.isEven ? r : r * (points == 4 ? 0.32 : .52);
      final p = Offset(x + math.sin(a) * d, y - math.cos(a) * d);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  static final _random = math.Random(7);
  static final grains = List.generate(
      260,
      (_) => Offset(
          10 + _random.nextDouble() * 160, 10 + _random.nextDouble() * 240));
  @override
  void paint(Canvas canvas, Size size) {
    final elapsed = reduce ? progress : sample();
    final scale = math.min(size.width, size.height) / 360;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    const ink = Color(0xff38366d);
    const accent = Color(0xffffb240);
    const gold = Color(0xffffdc72);
    const sky = Color(0xff94baff);
    Paint fill(Color c) => Paint()..color = c;
    Paint line(Color c, double width) => fill(c)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset.zero, 156,
        fill(dark ? const Color(0xff282949) : const Color(0xffebefff)));
    canvas.drawCircle(Offset.zero, 164, line(sky.withAlpha(84), 1.4));
    if (elapsed > 0) {
      canvas.drawArc(const Rect.fromLTWH(-164, -164, 328, 328), -math.pi / 2,
          2 * math.pi * elapsed, false, line(const Color(0xff8283eb), 3));
    }
    for (final (x, y, r, c) in const [
      (-121.0, -64.0, 13.0, accent),
      (123.0, 57.0, 12.0, accent),
      (111.0, -90.0, 8.0, sky),
      (-106.0, 94.0, 8.0, sky),
      (-97.0, -46.0, 5.0, sky),
      (101.0, 39.0, 5.0, sky),
      (136.0, -32.0, 5.0, gold),
      (-134.0, 32.0, 5.0, gold)
    ]) {
      canvas.drawPath(star(x, y, r), fill(c));
    }
    canvas.drawOval(
        const Rect.fromLTWH(-85, 128, 170, 12), fill(sky.withAlpha(72)));
    final turn = reduce
        ? (started ? 1.0 : 0.0)
        : Curves.easeInOutCubic.transform(flip.value);
    canvas.rotate((turn - 1) * math.pi);
    canvas.translate(-90, -130);
    canvas.drawPath(
        bowl, fill(dark ? const Color(0xff505680) : const Color(0xffadd7ff)));
    canvas.save();
    canvas.clipPath(bowl);
    canvas.drawPath(
        Path()
          ..moveTo(25, 20)
          ..cubicTo(20, 100, 88, 97, 88, 130)
          ..cubicTo(88, 163, 20, 160, 25, 240)
          ..lineTo(145, 240)
          ..cubicTo(159, 162, 94, 164, 94, 130)
          ..cubicTo(94, 96, 159, 98, 145, 20)
          ..close(),
        fill(dark ? const Color(0xff656e9c) : const Color(0xffe1f6ff)));
    for (int i = 0; i < 2; i++) {
      canvas.drawPath(
          Path()
            ..moveTo(0, 16)
            ..lineTo(180, 16)
            ..lineTo(180, 40)
            ..quadraticBezierTo(88, 28, 0, 40)
            ..close(),
          fill(const Color(0x445f70dd)));
      canvas.translate(180, 260);
      canvas.rotate(math.pi);
    }
    final amount = elapsed.clamp(0.0, 1.0);
    final surface = 130 - 103 * math.sqrt(1 - amount);
    final floor = 236 - 74 * (1 - math.sqrt(1 - amount));
    final pile = math.min(26.0, math.sqrt(amount) * 61);
    final top = Path()
      ..moveTo(0, surface)
      ..quadraticBezierTo(90, surface + 7 * (1 - amount), 180, surface)
      ..lineTo(180, 130)
      ..lineTo(0, 130)
      ..close();
    final bottom = Path()
      ..moveTo(0, floor)
      ..cubicTo(58, floor, 77, floor - pile, 90, floor - pile)
      ..cubicTo(103, floor - pile, 122, floor, 180, floor)
      ..lineTo(180, 260)
      ..lineTo(0, 260)
      ..close();
    final dust = Paint();
    void drawSand(Path path) {
      canvas.drawPath(path, fill(const Color(0xffffb348)));
      canvas.save();
      canvas.clipPath(path);
      canvas.drawPath(path, line(const Color(0xffffe68b), 19));
      canvas.drawPath(bowl, line(const Color(0x9bf47942), 29));
      for (final p in grains) {
        canvas.drawCircle(
            p,
            p.dx.floor() % 3 == 0 ? 1.45 : .85,
            dust
              ..color = p.dx.floor().isEven
                  ? const Color(0xffef8840)
                  : const Color(0xffffec99));
      }
      for (final p in const [
        Offset(63, 65),
        Offset(106, 86),
        Offset(122, 51),
        Offset(117, 195),
        Offset(74, 174),
        Offset(58, 209)
      ]) {
        canvas.drawPath(star(p.dx, p.dy, 5), fill(Colors.white));
      }
      canvas.restore();
    }

    if (amount < 1) drawSand(top);
    if (amount > 0) drawSand(bottom);
    if (started && turn > .985 && amount < 1) {
      final length = floor - pile - 129;
      canvas.drawLine(
          const Offset(90, 128),
          Offset(90, floor - pile + 1),
          Paint()
            ..strokeWidth = .85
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
    for (int i = 0; i < 2; i++) {
      canvas.drawPath(
          Path()
            ..moveTo(33, 45)
            ..quadraticBezierTo(35, 67, 52, 80),
          line(Colors.white.withAlpha(220), 7));
      canvas.drawCircle(const Offset(61, 87), 3, fill(Colors.white));
      canvas.drawPath(star(125, 66, 8), fill(Colors.white));
      canvas.translate(180, 260);
      canvas.rotate(math.pi);
    }
    canvas.restore();
    canvas.drawPath(bowl, line(ink, 3.5));
    for (int i = 0; i < 2; i++) {
      void bar(double x, double y, double width, double height, Color c,
          double stroke) {
        final rect = RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, width, height), Radius.circular(height / 2));
        canvas.drawRRect(rect, fill(c));
        if (stroke > 0) {
          canvas.drawRRect(rect, line(ink, stroke));
        }
      }

      bar(11, 14, 158, 12, gold, 3);
      bar(1, 1, 178, 20, const Color(0xff5b59ac), 3.5);
      bar(3, 3, 174, 11, const Color(0xff929bfa), 0);
      canvas.drawLine(const Offset(14, 7), const Offset(46, 7),
          line(const Color(0xffe3e6ff), 3));
      for (final x in [65.0, 115.0]) {
        canvas.drawPath(star(x, 11, 5), fill(Colors.white));
      }
      canvas.drawCircle(const Offset(90, 12), 15, fill(gold));
      canvas.drawCircle(const Offset(90, 12), 15, line(ink, 3));
      canvas.drawPath(
          star(90, 12, 10, points: 5), fill(const Color(0xfff59038)));
      canvas.drawPath(
          star(90, 12, 7, points: 5), fill(const Color(0xfffffae2)));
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
      reduce != old.reduce;
}
