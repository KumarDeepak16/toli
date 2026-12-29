import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import 'buddy.dart';
import 'kit.dart';

/// A rendered object from assets/cast.
class Prop extends StatelessWidget {
  const Prop(this.name, {super.key, this.size = 96});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Art.version,
    builder: (_, _) => SizedBox.square(
      dimension: size,
      child: RawImage(image: Art.of(name), fit: BoxFit.contain, filterQuality: FilterQuality.medium),
    ),
  );
}

/// The mascot of a game, a hand (stone, paper, scissors) or a mark (x, o).
class GameArt extends StatelessWidget {
  const GameArt(this.kind, {super.key, this.size = 96});
  final String kind;
  final double size;

  @override
  Widget build(BuildContext context) => switch (kind) {
    'stone' || 'paper' || 'scissors' => Prop('h-$kind', size: size),
    'rps' => SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -size * .06,
            bottom: -size * .04,
            child: Transform.rotate(angle: -.24, child: Prop('h-stone', size: size * .70)),
          ),
          Positioned(
            right: -size * .08,
            top: -size * .02,
            child: Transform.rotate(angle: .22, child: Prop('h-scissors', size: size * .76)),
          ),
        ],
      ),
    ),
    _ => Prop('g-$kind', size: size),
  };
}

/// Dumbo and four friends, shoulder to shoulder, who hop one after another.
class Gang extends StatelessWidget {
  const Gang(this.beat, {super.key});
  final Animation<double> beat;

  /// Look, width, x from the middle, y from the top; all relative.
  static const _crew = [
    ([3, 5, 1, 1, 0], .34, -.80, .20),
    ([shapeCount + 1, 0, 0, 1, 0], .48, -.49, .04),
    ([2, 2, 0, 4, 0], .33, .84, .22),
    ([shapeCount + 4, 0, 0, 0, 0], .48, .48, .04),
    ([dumbo, 3, 0, 1, 0], .46, 0.0, .24),
  ];
  static Future<void> load() => Art.forLooks([for (final (look, _, _, _) in _crew) look]);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      final w = b.maxWidth, h = w * .43;
      // As tall as the pictures. Whatever comes below hides where they end.
      return SizedBox(
        width: w,
        height: w * .52,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (i, (look, size, x, y)) in _crew.indexed)
              Positioned(
                left: w / 2 + x * w * .46 - size * w / 2,
                top: y * h - 4,
                child: AnimatedBuilder(
                  animation: beat,
                  // The picture is painted once; only its layer moves.
                  child: RepaintBoundary(
                    child: Buddy(look, size: size * w, disc: false, mood: Mood.happy),
                  ),
                  builder: (_, child) {
                    final p = (beat.value * 1.5 - i * .125).clamp(0.0, 1.0), up = sin(p * pi), lean = sin(p * 2 * pi) * .035;
                    return Transform(
                      alignment: Alignment.bottomCenter,
                      transform: Matrix4.translationValues(0, -up * up * h * .13, 0)
                        ..rotateZ(lean)
                        ..scaleByDouble(1 - lean, 1 + lean, 1, 1),
                      child: child,
                    );
                  },
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// The three friends of the app icon, on the icon's own 100 x 100 field:
/// middle, width, height, lean, colour, face height and size.
const trio = [
  (Offset(32, 58), 35.0, 74.0, -.12, Color(0xFFFF5E9A), -19.0, .82),
  (Offset(68, 54), 35.0, 78.0, .12, Color(0xFF4A86FF), -21.0, .82),
  (Offset(50, 99), 64.0, 92.0, 0.0, Color(0xFFFFB92E), -20.0, 1.25),
];

/// Two glossy oval eyes and a smile. [look] moves the eyes, [open] is 0 with the eyes shut.
void drawFace(Canvas c, Offset o, double k, {Offset look = Offset.zero, double open = 1}) {
  for (final d in const [-1.0, 1.0]) {
    final e = Rect.fromCenter(center: o + Offset(d * 7.2 * k, 0) + look * k, width: 5.4 * k, height: max(1.4, 8 * open) * k);
    if (open < .4) {
      c.drawOval(e, Paint()..color = BuddyPainter.ink);
      continue;
    }
    c.drawOval(e, Paint()..color = BuddyPainter.ink);
    c.drawCircle(e.center + Offset(-.7 * k, -1.8 * k), 1.35 * k, Paint()..color = const Color(0xFFFFFFFF));
  }
  c.drawArc(Rect.fromCenter(center: o + Offset(0, 4.6 * k), width: 9.4 * k, height: 7.6 * k), .3, pi - .6, false, BuddyPainter.line(2.1 * k));
}

/// The app icon, alive: flat like the real one, but the three duck, peek over the edge, look
/// around and hug. Once by itself, then at every tap.
class LiveIcon extends StatefulWidget {
  const LiveIcon({super.key, this.size = 150});
  final double size;
  @override
  State<LiveIcon> createState() => _LiveIconState();
}

class _LiveIconState extends State<LiveIcon> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3000));

  @override
  void initState() {
    super.initState();
    Calm.on.value ? _c.value = 1 : _c.forward(from: .12);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Tap(
    sound: 'pop',
    label: 'Toli',
    onTap: () => _c.forward(from: 0),
    child: SizedBox.square(
      dimension: widget.size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(widget.size * .3)),
          shadows: const [BoxShadow(color: Color(0x40191824), blurRadius: 26, offset: Offset(0, 12))],
        ),
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(widget.size * .3),
          child: RepaintBoundary(child: CustomPaint(painter: _LiveTrio(_c))),
        ),
      ),
    ),
  );
}

class _LiveTrio extends CustomPainter {
  _LiveTrio(this.t) : super(repaint: t);
  final Animation<double> t;

  static double _step(double v, double from, double long) => ((v - from) / long).clamp(0.0, 1.0);

  @override
  void paint(Canvas c, Size s) {
    final v = t.value;
    c
      ..scale(s.width / 100)
      ..drawColor(const Color(0xFF191824), BlendMode.src)
      ..drawCircle(const Offset(50, 102), 62, Paint()..color = const Color(0xFF2B2940));
    // Down, up to the eyes, a look to each side, all the way up.
    final duck = 1 - Curves.easeInCubic.transform(_step(v, 0, .1));
    for (final (i, (at, w, h, lean, color, faceY, k)) in trio.indexed) {
      final peek = Curves.easeOutBack.transform(_step(v, .16 + i * .07, .16)), rise = Curves.elasticOut.transform(_step(v, .58 + i * .06, .3));
      final up = v < .1 ? duck : peek * .45 + rise * .55;
      final look = sin(_step(v, .3, .28) * pi * 2) * 3.4, shut = _step(v, .5 + i * .03, .05), wink = _step(v, .9 + i * .02, .06);
      c
        ..save()
        ..translate(at.dx, at.dy + (1 - up) * 74)
        ..rotate(lean)
        ..drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(-w / 2, -h / 2, w, h + 60), topLeft: Radius.circular(w / 2), topRight: Radius.circular(w / 2)),
          Paint()..color = color,
        );
      drawFace(c, Offset(0, faceY), k, look: Offset(look, 0), open: 1 - sin(shut * pi) - sin(wink * pi));
      c.restore();
    }
    final hug = Curves.easeOutBack.transform(_step(v, .84, .12)) * (v < .1 ? 0 : 1);
    if (hug > 0) {
      for (final (x, i) in const [(26.0, 0), (74.0, 1)]) {
        c.drawOval(Rect.fromCenter(center: Offset(x, 69), width: 15 * hug, height: 12 * hug), Paint()..color = trio[i].$5);
      }
    }
  }

  @override
  bool shouldRepaint(_LiveTrio o) => false;
}
