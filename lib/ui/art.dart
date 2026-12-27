import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'buddy.dart';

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
    ([shapeCount + 1, 0, 0, 1, 0], .42, -.44, .06),
    ([2, 2, 0, 4, 0], .33, .84, .22),
    ([shapeCount + 4, 0, 0, 0, 0], .42, .42, .06),
    ([dumbo, 3, 0, 1, 0], .46, 0.0, .24),
  ];
  static Future<void> load() => Art.forLooks([for (final (look, _, _, _) in _crew) look]);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      final w = b.maxWidth, h = w * .43;
      // Shorter than the pictures, so whatever comes below hides where they end.
      return SizedBox(
        width: w,
        height: w * .39,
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

/// Two glossy oval eyes and a smile.
void drawFace(Canvas c, Offset o, double k) {
  for (final d in const [-1.0, 1.0]) {
    final e = Rect.fromCenter(center: o + Offset(d * 7.2 * k, 0), width: 5.4 * k, height: 8 * k);
    c.drawOval(e, Paint()..color = BuddyPainter.ink);
    c.drawCircle(e.center + Offset(-.7 * k, -1.8 * k), 1.35 * k, Paint()..color = const Color(0xFFFFFFFF));
  }
  c.drawArc(Rect.fromCenter(center: o + Offset(0, 4.6 * k), width: 9.4 * k, height: 7.6 * k), .3, pi - .6, false, BuddyPainter.line(2.1 * k));
}
