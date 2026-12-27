import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import 'theme.dart';

enum Mood { idle, happy, sad, shock, think, sleep, love, angry, wink, cheer }

const lookCounts = [6, 8, 5, 5, 8, 6];
const lookNames = ['Shape', 'Colour', 'Eyes', 'Mouth', 'Hair', 'Extras'];

List<int> randomLook([Random? r]) {
  final rng = r ?? Random();
  return [for (final n in lookCounts) rng.nextInt(n)];
}

/// A character. Still by default; it blinks and glances now and then, so
/// dozens on screen cost nothing between blinks.
class Buddy extends StatefulWidget {
  const Buddy(this.look, {super.key, this.size = 64, this.mood = Mood.idle, this.alive = true, this.gaze});
  final List<int> look;
  final double size;
  final Mood mood;
  final bool alive;

  /// Fixed look direction, -1..1 each way.
  final Offset? gaze;

  @override
  State<Buddy> createState() => _BuddyState();
}

class _BuddyState extends State<Buddy> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  Timer? _next;
  bool _hop = false;
  Offset _from = Offset.zero, _to = Offset.zero;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    Calm.on.addListener(_plan);
    _plan();
  }

  void _plan() {
    _next?.cancel();
    if (!widget.alive || Calm.on.value) return;
    _next = Timer(Duration(milliseconds: 1800 + _rng.nextInt(4200)), () {
      if (mounted && TickerMode.valuesOf(context).enabled) _play(hop: false);
      _plan();
    });
  }

  void _play({required bool hop}) {
    _hop = hop;
    _from = _to;
    _to = _rng.nextBool() ? Offset.zero : Offset(_rng.nextDouble() * 1.6 - .8, _rng.nextDouble() * 1.0 - .5);
    _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(Buddy old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood && !Calm.on.value) _play(hop: true);
    if (old.alive != widget.alive) _plan();
  }

  @override
  void dispose() {
    Calm.on.removeListener(_plan);
    _next?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final t = _c.value;
        final blink = _c.isAnimating && !_hop ? (1 - ((t * 520 - 80).abs() / 80)).clamp(0.0, 1.0) : 0.0;
        // Squash, stretch, settle.
        final s = _hop && _c.isAnimating ? sin(t * pi * 3) * (1 - t) * .14 : 0.0;
        final gaze = widget.gaze ?? Offset.lerp(_from, _to, Ease.out.transform(t))!;
        return CustomPaint(
          size: Size.square(widget.size),
          painter: BuddyPainter(widget.look, widget.mood, blink: blink, squash: s, gaze: gaze),
        );
      },
    ),
  );
}

/// Draws on a 100 x 100 field, so one set of numbers fits every size.
class BuddyPainter extends CustomPainter {
  BuddyPainter(this.look, this.mood, {this.blink = 0, this.squash = 0, this.gaze = Offset.zero});
  final List<int> look;
  final Mood mood;
  final double blink, squash;
  final Offset gaze;

  static Path body(int i) {
    final p = Path();
    switch (i) {
      case 1:
        p.addRSuperellipse(RSuperellipse.fromLTRBR(14, 18, 86, 90, const Radius.circular(30)));
      case 2:
        for (var k = 0; k < 7; k++) {
          final a = k * 2 * pi / 7 - pi / 2;
          p.addOval(Rect.fromCircle(center: Offset(50 + 22 * cos(a), 54 + 22 * sin(a)), radius: 17));
        }
        p.addOval(Rect.fromCircle(center: const Offset(50, 54), radius: 26));
        return Path.combine(PathOperation.union, p, Path());
      case 3:
        p
          ..moveTo(50, 27)
          ..cubicTo(58, 12, 90, 14, 88, 46)
          ..cubicTo(90, 76, 74, 90, 50, 90)
          ..cubicTo(26, 90, 10, 76, 12, 46)
          ..cubicTo(10, 14, 42, 12, 50, 27)
          ..close();
      case 4:
        p
          ..moveTo(14, 82)
          ..lineTo(14, 54)
          ..cubicTo(14, 8, 86, 8, 86, 54)
          ..lineTo(86, 82)
          ..cubicTo(86, 94, 72, 92, 68, 84)
          ..cubicTo(64, 93, 54, 93, 50, 84)
          ..cubicTo(46, 93, 36, 93, 32, 84)
          ..cubicTo(28, 92, 14, 94, 14, 82)
          ..close();
      case 5:
        p
          ..moveTo(50, 14)
          ..cubicTo(68, 14, 72, 34, 80, 48)
          ..cubicTo(94, 74, 76, 91, 50, 91)
          ..cubicTo(24, 91, 6, 74, 20, 48)
          ..cubicTo(28, 34, 32, 14, 50, 14)
          ..close();
      default:
        p.addOval(Rect.fromCircle(center: const Offset(50, 54), radius: 37));
    }
    return p;
  }

  static final _bodies = [for (var i = 0; i < 6; i++) body(i)];

  static Paint line(double w, [Color c = C.ink]) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    if (squash != 0) {
      canvas
        ..translate(50, 91)
        ..scale(1 + squash, 1 - squash)
        ..translate(-50, -91);
    }
    final [shape, colour, eyes, mouth, top, extra] = [for (var i = 0; i < 6; i++) look[i] % lookCounts[i]];
    final c = C.looks[colour];
    final path = _bodies[shape];
    canvas.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(.25, .35),
          radius: .75,
          colors: [c, c, Color.lerp(c, C.paper, .42)!],
          stops: const [0, .35, 1],
        ).createShader(const Rect.fromLTWH(10, 14, 80, 80)),
    );
    _top(canvas, top, shape);
    _eyes(canvas, eyes);
    _mouth(canvas, mouth);
    _extra(canvas, extra);
    canvas.restore();
  }

  void _eyes(Canvas canvas, int kind) {
    final ink = line(4.6);
    void arcs(bool up) {
      for (final x in [37.0, 63.0]) {
        canvas.drawArc(Rect.fromCenter(center: Offset(x, up ? 50 : 45), width: 14, height: 12), up ? pi + .3 : .3, pi - .6, false, ink);
      }
    }

    if (mood == Mood.happy || mood == Mood.cheer) return arcs(true);
    if (mood == Mood.sleep) return arcs(false);
    if (mood == Mood.love) {
      for (final x in [36.0, 64.0]) {
        final h = Path()
          ..moveTo(x, 55)
          ..cubicTo(x - 15, 45, x - 7, 35, x, 42)
          ..cubicTo(x + 7, 35, x + 15, 45, x, 55);
        canvas.drawPath(h, Paint()..color = C.ink);
      }
      return;
    }
    final open = 1 - blink;
    final g = mood == Mood.think
        ? const Offset(.7, -.9)
        : mood == Mood.sad
        ? const Offset(0, .7)
        : gaze;
    final winking = mood == Mood.wink || (kind == 4 && mood == Mood.idle);
    if (kind == 1) {
      // Two tall ink dots.
      for (final x in [39.0, 61.0]) {
        if (winking && x > 50) continue;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x + g.dx * 3, 47 + g.dy * 3), width: 8.5, height: max(3, 17 * open)),
            const Radius.circular(5),
          ),
          Paint()..color = C.ink,
        );
      }
    } else {
      final one = kind == 3;
      final r = one ? 15.0 : 11.5;
      for (final x in one ? [50.0] : [38.5, 61.5]) {
        if (winking && x > 50) {
          canvas.drawArc(Rect.fromCenter(center: Offset(x, 49), width: 15, height: 12), pi + .3, pi - .6, false, ink);
          continue;
        }
        if (open < .15) {
          canvas.drawLine(Offset(x - r * .7, 47), Offset(x + r * .7, 47), ink);
          continue;
        }
        final eye = Rect.fromCenter(center: Offset(x, 46), width: r * 2, height: r * 2.15 * open);
        canvas.drawOval(eye, Paint()..color = C.paper);
        canvas.save();
        canvas.clipPath(Path()..addOval(eye));
        final pr = r * (mood == Mood.shock ? .34 : .56);
        final at = Offset(x + g.dx * r * .38, 46 + g.dy * r * .4);
        canvas.drawCircle(at, pr, Paint()..color = C.ink);
        canvas.drawCircle(at + Offset(pr * .34, -pr * .36), pr * .28, Paint()..color = C.paper);
        if (kind == 2 || mood == Mood.angry) {
          final lid = Path()..addRect(Rect.fromLTRB(x - r, 30, x + r, 44));
          canvas.drawPath(lid, Paint()..color = C.deep(C.looks[look[1] % 8], .06));
        }
        canvas.restore();
        if (kind == 2) canvas.drawLine(Offset(x - r, 44), Offset(x + r, 44), line(3.2));
      }
    }
    if (mood == Mood.angry) {
      canvas
        ..drawLine(const Offset(27, 31), const Offset(43, 37), ink)
        ..drawLine(const Offset(73, 31), const Offset(57, 37), ink);
    } else if (mood == Mood.sad) {
      canvas
        ..drawLine(const Offset(28, 34), const Offset(42, 29), line(3.6))
        ..drawLine(const Offset(72, 34), const Offset(58, 29), line(3.6));
    }
  }

  void _mouth(Canvas canvas, int kind) {
    void laugh() {
      final p = Path()
        ..moveTo(37, 63)
        ..quadraticBezierTo(50, 67, 63, 63)
        ..cubicTo(63, 84, 37, 84, 37, 63)
        ..close();
      canvas.drawPath(p, Paint()..color = C.ink);
      canvas.save();
      canvas.clipPath(p);
      canvas
        ..drawOval(const Rect.fromLTWH(41, 73, 18, 12), Paint()..color = const Color(0xFFF2564B))
        ..drawRect(const Rect.fromLTWH(38, 60, 24, 7), Paint()..color = C.paper)
        ..restore();
    }

    final p = line(4.6);
    switch (mood) {
      case Mood.happy || Mood.cheer:
        return laugh();
      case Mood.sad:
        return canvas.drawArc(const Rect.fromLTWH(41, 67, 18, 13), pi + .35, pi - .7, false, p);
      case Mood.shock:
        return canvas.drawOval(const Rect.fromLTWH(44, 63, 12, 15), Paint()..color = C.ink);
      case Mood.think:
        return canvas.drawLine(const Offset(44, 70), const Offset(57, 67), p);
      case Mood.sleep:
        return canvas.drawOval(const Rect.fromLTWH(46.5, 64, 7, 7), Paint()..color = C.ink);
      case Mood.angry:
        return canvas.drawLine(const Offset(42, 70), const Offset(58, 70), p);
      default:
    }
    switch (kind) {
      case 1:
        laugh();
      case 2:
        canvas.drawPath(
          Path()
            ..moveTo(42, 69)
            ..quadraticBezierTo(54, 74, 61, 63),
          p,
        );
      case 3:
        canvas.drawOval(const Rect.fromLTWH(46, 64, 8, 9), Paint()..color = C.ink);
      case 4:
        canvas.drawPath(
          Path()
            ..moveTo(38, 65)
            ..quadraticBezierTo(44, 74, 50, 66)
            ..quadraticBezierTo(56, 74, 62, 65),
          p,
        );
      default:
        canvas.drawArc(const Rect.fromLTWH(39, 56, 22, 18), .35, pi - .7, false, p);
    }
  }

  void _top(Canvas canvas, int kind, int shape) {
    // Some shapes start lower than others.
    final y = const [17.0, 18.0, 15.0, 19.0, 19.0, 14.0][shape];
    final ink = Paint()..color = C.ink;
    switch (kind) {
      case 1: // swoosh
        canvas.drawPath(
          Path()
            ..moveTo(14, y + 25)
            ..cubicTo(26, y + 22, 40, y + 12, 47, y - 4)
            ..cubicTo(54, y + 10, 66, y + 13, 78, y + 9),
          line(7),
        );
      case 2: // curl
        canvas.drawPath(
          Path()
            ..moveTo(24, y + 9)
            ..cubicTo(38, y + 15, 52, y + 10, 57, y + 1)
            ..cubicTo(61, y - 9, 48, y - 12, 48, y - 3)
            ..cubicTo(48, y + 8, 70, y + 16, 86, y + 21),
          line(6.4),
        );
      case 3: // bun with a jasmine string
        canvas
          ..drawCircle(Offset(50, y - 3), 12, ink)
          ..drawPath(
            Path()
              ..moveTo(22, y + 18)
              ..quadraticBezierTo(50, y - 14, 78, y + 18)
              ..quadraticBezierTo(50, y + 2, 22, y + 18),
            ink,
          );
        for (var i = 0; i < 6; i++) {
          final a = pi + (i + .5) * pi / 6;
          canvas.drawCircle(Offset(50 + 12 * cos(a), y - 3 + 12 * sin(a)), 3.1, Paint()..color = C.paper);
          canvas.drawCircle(Offset(50 + 12 * cos(a), y - 3 + 12 * sin(a)), 1, Paint()..color = C.genda);
        }
      case 4: // pagri
        final c = look[1] % 8 == 3 ? C.genda : C.mirch;
        final wrap = Path()
          ..moveTo(14, y + 21)
          ..cubicTo(12, y - 14, 88, y - 14, 86, y + 21)
          ..quadraticBezierTo(50, y + 4, 14, y + 21)
          ..close();
        canvas.drawPath(wrap, Paint()..color = c);
        canvas.drawPath(wrap, line(2.4, C.deep(c, .2)));
        for (final dx in [0.0, 14.0]) {
          canvas.drawPath(
            Path()
              ..moveTo(20 + dx, y + 14)
              ..quadraticBezierTo(44 + dx, y + 6, 66 + dx * .8, y - 6),
            line(2.4, C.deep(c, .2)),
          );
        }
        canvas.drawCircle(Offset(50, y + 3), 4.4, Paint()..color = C.paper);
        canvas.drawCircle(Offset(50, y + 3), 2.2, Paint()..color = C.mor);
      case 5: // spikes
        final p = Path()..moveTo(22, y + 16);
        for (final (x, h) in [(28.0, -2.0), (36.0, 7.0), (43.0, -8.0), (51.0, 5.0), (59.0, -8.0), (65.0, 7.0), (73.0, -1.0), (79.0, 17.0)]) {
          p.lineTo(x, y + h);
        }
        canvas.drawPath(
          p
            ..quadraticBezierTo(50, y + 4, 22, y + 16)
            ..close(),
          ink,
        );
        canvas.drawPath(p, line(3));
      case 6: // two buns
        canvas
          ..drawCircle(Offset(24, y + 4), 11, ink)
          ..drawCircle(Offset(76, y + 4), 11, ink)
          ..drawPath(
            Path()
              ..moveTo(22, y + 18)
              ..quadraticBezierTo(50, y - 13, 78, y + 18)
              ..quadraticBezierTo(50, y + 3, 22, y + 18),
            ink,
          );
      case 7: // sprout
        canvas.drawPath(
          Path()
            ..moveTo(50, y + 2)
            ..quadraticBezierTo(49, y - 6, 51, y - 9),
          line(3.6),
        );
        for (final s in [-1, 1]) {
          canvas.drawPath(
            Path()
              ..moveTo(51, y - 8)
              ..quadraticBezierTo(51 + s * 6, y - 21, 51 + s * 18, y - 15)
              ..quadraticBezierTo(51 + s * 14, y - 4, 51, y - 8),
            Paint()..color = s < 0 ? C.tota : C.deep(C.tota, .16),
          );
        }
    }
  }

  void _extra(Canvas canvas, int kind) {
    switch (kind) {
      case 1: // bindi
        canvas.drawCircle(const Offset(50, 33), 3.4, Paint()..color = look[1] % 8 == 3 ? C.ink : const Color(0xFFD9202E));
      case 2: // glasses
        for (final x in [37.5, 62.5]) {
          canvas.drawCircle(Offset(x, 46), 14, line(3.4));
        }
        canvas.drawLine(const Offset(47, 43.5), const Offset(53, 43.5), line(3.4));
      case 3: // moustache
        final m = Path()..moveTo(50, 60);
        for (final s in [-1, 1]) {
          m
            ..moveTo(50, 59)
            ..cubicTo(50 + s * 6, 55, 50 + s * 16, 58, 50 + s * 23, 53)
            ..cubicTo(50 + s * 22, 64, 50 + s * 8, 67, 50, 62);
        }
        canvas.drawPath(m, Paint()..color = C.ink);
      case 4: // blush
        for (final x in [25.0, 75.0]) {
          canvas.drawOval(Rect.fromCenter(center: Offset(x, 60), width: 12, height: 7), Paint()..color = const Color(0x66E8355A));
        }
      case 5: // jhumka
        for (final x in [14.5, 85.5]) {
          final g = Paint()..color = const Color(0xFFE8A412);
          canvas
            ..drawCircle(Offset(x, 61), 2.6, g)
            ..drawPath(
              Path()
                ..moveTo(x - 6, 74)
                ..quadraticBezierTo(x - 5, 64, x, 64)
                ..quadraticBezierTo(x + 5, 64, x + 6, 74)
                ..close(),
              g,
            )
            ..drawCircle(Offset(x, 76.5), 1.9, Paint()..color = C.paper);
        }
    }
  }

  @override
  bool shouldRepaint(BuddyPainter o) => o.blink != blink || o.squash != squash || o.gaze != gaze || o.mood != mood || !_same(o.look, look);
  static bool _same(List<int> a, List<int> b) {
    for (var i = 0; i < 6; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Runs [onTick] once per frame while mounted. For the few things that truly move all the time.
class Ticking extends StatefulWidget {
  const Ticking({super.key, required this.builder});
  final Widget Function(BuildContext, double seconds) builder;
  @override
  State<Ticking> createState() => _TickingState();
}

class _TickingState extends State<Ticking> with SingleTickerProviderStateMixin {
  final _t = ValueNotifier(0.0);
  late final Ticker _k = createTicker((d) => _t.value = d.inMicroseconds / 1e6);

  @override
  void initState() {
    super.initState();
    Calm.on.addListener(_sync);
    _sync();
  }

  void _sync() => Calm.on.value ? _k.stop() : (_k.isActive ? null : _k.start());

  @override
  void dispose() {
    Calm.on.removeListener(_sync);
    _k.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: _t, builder: (c, t, _) => widget.builder(c, t));
}
