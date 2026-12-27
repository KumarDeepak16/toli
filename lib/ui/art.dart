import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'buddy.dart';
import 'theme.dart';

/// Every object in Toli has eyes. These are the game mascots, used on cards,
/// tiles and hands. Drawn on a 100 x 100 field.
class GameArt extends StatelessWidget {
  const GameArt(this.kind, {super.key, this.size = 96});
  final String kind;
  final double size;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: Size.square(size), painter: ArtPainter(kind)),
  );
}

class ArtPainter extends CustomPainter {
  ArtPainter(this.kind);
  final String kind;

  static void eyes(Canvas c, Offset at, double r, {double gap = 2.3, Offset gaze = const Offset(.3, .3)}) {
    for (final s in [-1, 1]) {
      final o = at + Offset(s * r * gap / 2, 0);
      c
        ..drawOval(Rect.fromCenter(center: o, width: r * 2, height: r * 2.2), Paint()..color = C.paper)
        ..drawCircle(o + gaze * r, r * .55, Paint()..color = C.ink)
        ..drawCircle(o + gaze * r + Offset(r * .18, -r * .2), r * .16, Paint()..color = C.paper);
    }
  }

  static void smile(Canvas c, Offset at, double w, [double stroke = 3.6]) =>
      c.drawArc(Rect.fromCenter(center: at, width: w, height: w * .7), .35, pi - .7, false, BuddyPainter.line(stroke));

  static Paint fill(Color a, Rect r, [double light = .38]) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color.lerp(a, C.paper, light)!, a, C.deep(a, .1)],
      stops: const [0, .55, 1],
    ).createShader(r);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    switch (kind) {
      case 'doodle':
        _pencil(canvas);
      case 'bingo':
        _ball(canvas);
      case 'ttt':
        _cross(canvas);
      case 'rps':
        canvas
          ..save()
          ..translate(-2, 22)
          ..scale(.62);
        hand(canvas, 0);
        canvas
          ..restore()
          ..save()
          ..translate(38, -2)
          ..scale(.62);
        hand(canvas, 2);
        canvas.restore();
      case 'guess':
        _dice(canvas);
      case 'stone':
        hand(canvas, 0);
      case 'paper':
        hand(canvas, 1);
      case 'scissors':
        hand(canvas, 2);
      case 'x':
        _x(canvas, C.ink, 1);
      case 'oo':
        _o(canvas, C.mirch);
    }
    canvas.restore();
  }

  void _pencil(Canvas c) {
    c.save();
    c.translate(54, 48);
    c.rotate(.62);
    const r = Rect.fromLTRB(-16, -46, 16, 26);
    c.drawRRect(
      RRect.fromRectAndCorners(const Rect.fromLTRB(-16, -48, 16, -32), topLeft: const Radius.circular(12), topRight: const Radius.circular(12)),
      Paint()..color = C.rani,
    );
    c.drawRect(const Rect.fromLTRB(-16, -35, 16, -28), Paint()..color = C.mist);
    c.drawRect(const Rect.fromLTRB(-16, -28, 16, 24), fill(C.mor, r));
    c.drawPath(
      Path()
        ..moveTo(-16, 24)
        ..lineTo(16, 24)
        ..lineTo(0, 50)
        ..close(),
      Paint()..color = const Color(0xFFFFE3B8),
    );
    c.drawPath(
      Path()
        ..moveTo(-6, 40.5)
        ..lineTo(6, 40.5)
        ..lineTo(0, 50)
        ..close(),
      Paint()..color = C.ink,
    );
    eyes(c, const Offset(0, -9), 7, gaze: const Offset(-.2, .45));
    smile(c, const Offset(0, 6), 11, 3);
    c.restore();
    c.drawPath(
      Path()
        ..moveTo(8, 88)
        ..cubicTo(14, 74, 20, 98, 27, 88),
      BuddyPainter.line(4.4),
    );
  }

  void _ball(Canvas c) {
    const o = Offset(50, 52);
    c.drawCircle(
      o,
      40,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.4, -.5),
          colors: [Color.lerp(C.jamun, C.paper, .5)!, C.jamun, C.deep(C.jamun, .16)],
        ).createShader(Rect.fromCircle(center: o, radius: 42)),
    );
    c.drawCircle(o + const Offset(0, -6), 23, Paint()..color = C.paper);
    final t = TextPainter(
      text: TextSpan(text: '25', style: T.display(25)),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(c, Offset(50 - t.width / 2, 46 - t.height / 2));
    t.dispose();
    eyes(c, const Offset(50, 77), 6);
  }

  void _x(Canvas c, Color color, double k) {
    final p = BuddyPainter.line(20 * k, color);
    c
      ..drawLine(const Offset(24, 24), const Offset(76, 76), p)
      ..drawLine(const Offset(76, 24), const Offset(24, 76), p);
    eyes(c, const Offset(50, 48), 8.5);
  }

  void _o(Canvas c, Color color) {
    c.drawCircle(const Offset(50, 50), 28, BuddyPainter.line(19, color));
    eyes(c, const Offset(50, 24), 7.5, gaze: const Offset(0, .45));
  }

  void _cross(Canvas c) {
    c
      ..save()
      ..translate(-6, 18)
      ..scale(.74);
    _x(c, C.ink, 1);
    c
      ..restore()
      ..save()
      ..translate(39, -4)
      ..scale(.64);
    _o(c, C.genda);
    c.restore();
  }

  void _dice(Canvas c) {
    c.save();
    c.translate(50, 52);
    c.rotate(-.14);
    const r = Rect.fromLTRB(-37, -37, 37, 37);
    c.drawRSuperellipse(RSuperellipse.fromRectAndRadius(r, const Radius.circular(20)), fill(C.genda, r));
    final t = TextPainter(
      text: TextSpan(text: '?', style: T.display(38)),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(c, Offset(-t.width / 2, -t.height / 2 + 13));
    t.dispose();
    eyes(c, const Offset(0, -17), 8.5, gaze: const Offset(0, .4));
    c.restore();
  }

  /// 0 stone, 1 paper, 2 scissors.
  static void hand(Canvas c, int h) {
    switch (h) {
      case 0:
        final p = Path()
          ..moveTo(16, 62)
          ..cubicTo(12, 40, 30, 18, 52, 20)
          ..cubicTo(76, 20, 92, 42, 86, 66)
          ..cubicTo(82, 86, 62, 86, 48, 85)
          ..cubicTo(32, 86, 18, 82, 16, 62)
          ..close();
        c.drawPath(p, fill(const Color(0xFF8D93A8), const Rect.fromLTWH(12, 18, 78, 70), .45));
        c.drawPath(
          Path()
            ..moveTo(26, 44)
            ..quadraticBezierTo(34, 32, 44, 30),
          BuddyPainter.line(4, const Color(0x55FFFFFF)),
        );
        eyes(c, const Offset(52, 50), 9.5);
        c.drawLine(const Offset(44, 70), const Offset(60, 70), BuddyPainter.line(4.2));
      case 1:
        final p = Path()
          ..moveTo(24, 14)
          ..lineTo(64, 14)
          ..lineTo(80, 30)
          ..lineTo(78, 84)
          ..quadraticBezierTo(64, 78, 50, 84)
          ..quadraticBezierTo(36, 90, 21, 84)
          ..close();
        c.drawPath(p, fill(const Color(0xFFDDEBFF), const Rect.fromLTWH(20, 12, 62, 76), .7));
        c.drawPath(p, BuddyPainter.line(3.4, const Color(0xFFA9C4EE)));
        c.drawPath(
          Path()
            ..moveTo(64, 14)
            ..lineTo(64, 30)
            ..lineTo(80, 30)
            ..close(),
          Paint()..color = const Color(0xFFA9C4EE),
        );
        eyes(c, const Offset(50, 46), 9.5);
        smile(c, const Offset(50, 62), 17, 4);
      default:
        final blade = fill(const Color(0xFFC9CFDD), const Rect.fromLTWH(20, 4, 60, 56), .6);
        for (final s in [-1.0, 1.0]) {
          c.save();
          c.translate(50, 56);
          c.scale(s, 1);
          c.rotate(.36);
          c.drawPath(
            Path()
              ..moveTo(-6, 4)
              ..lineTo(-6, -44)
              ..quadraticBezierTo(-4, -54, 3, -46)
              ..lineTo(7, 4)
              ..close(),
            blade,
          );
          c.restore();
          c.drawCircle(Offset(50 + s * 21, 75), 14, BuddyPainter.line(9.5, s < 0 ? C.rani : C.mor));
          c.drawLine(Offset(50 + s * 3, 56), Offset(50 + s * 12, 65), BuddyPainter.line(9.5, s < 0 ? C.rani : C.mor));
        }
        eyes(c, const Offset(50, 53), 8.5, gaze: const Offset(0, .3));
    }
  }

  @override
  bool shouldRepaint(ArtPainter old) => old.kind != kind;
}

/// The mark: three friends peeking over each other.
class LogoPainter extends CustomPainter {
  LogoPainter({this.t = 1, this.ground = true});

  /// 0..1, each friend pops up in turn.
  final double t;
  final bool ground;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    if (ground)
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 100, 100),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(C.genda, C.paper, .3)!, C.genda],
          ).createShader(const Rect.fromLTWH(0, 0, 100, 100)),
      );
    void friend(double x, double top, double w, Color c, double from, Offset gaze, double eye) {
      final k = Ease.pop.transform(((t - from) / .5).clamp(0, 1));
      final y = top + (1 - k) * (104 - top);
      final r = Rect.fromLTWH(x - w / 2, y, w, 110);
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(w / 2)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(c, C.paper, .34)!, c],
            stops: const [0, .42],
          ).createShader(r),
      );
      ArtPainter.eyes(canvas, Offset(x, y + w * .5), eye, gaze: gaze);
    }

    friend(68, 24, 40, C.mor, 0, const Offset(-.4, .25), 7.4);
    friend(32, 37, 38, C.rani, .2, const Offset(.42, -.2), 7);
    friend(56, 58, 42, C.ink, .4, const Offset(0, -.42), 7.8);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoPainter o) => o.t != t;
}
