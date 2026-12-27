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

/// Dumbo and four friends, shoulder to shoulder. Same group on the splash and
/// on the home card, so one leads into the other.
class Gang extends StatelessWidget {
  const Gang(this.beat, {super.key, this.entrance = false, this.front});

  /// 0..1: they hop one after another, or, with [entrance], rise into place.
  final Animation<double> beat;
  final bool entrance;

  /// Only Dumbo (true) or only the four behind him (false), to put a hill between.
  final bool? front;

  /// Look, width, x from the middle, y from the top; all relative.
  static const _crew = [
    ([3, 5, 1, 1, 0], .34, -.80, .20),
    ([shapeCount + 1, 0, 0, 1, 0], .42, -.44, .06),
    ([2, 2, 0, 4, 0], .33, .84, .22),
    ([shapeCount + 4, 0, 0, 0, 0], .42, .42, .06),
    ([dumbo, 3, 0, 1, 0], .46, 0.0, .24),
  ];
  static Future<void> load() => Art.forLooks([for (final (look, _, _, _) in _crew) look]);

  /// A soft spring: past the mark once, by a few percent, then still.
  static double spring(double p) => p >= 1 ? 1 : 1 - exp(-6 * p) * cos(6.5 * p);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      final w = b.maxWidth, h = w * .43;
      return SizedBox(
        width: w,
        height: h,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (i, (look, size, x, y)) in _crew.indexed)
              if (front == null || front == (look[0] == dumbo))
                Positioned(
                  left: w / 2 + x * w * .46 - size * w / 2,
                  top: y * h - 4,
                  child: AnimatedBuilder(
                    animation: beat,
                    // The picture is painted once; only its layer moves.
                    child: RepaintBoundary(
                      child: Buddy(look, size: size * w, disc: false, mood: Mood.happy, alive: !entrance),
                    ),
                    builder: (_, child) {
                      double dy, turn, sx = 1, sy = 1, fade = 1;
                      if (entrance) {
                        final p = ((beat.value - .10 - i * .07) / .56).clamp(0.0, 1.0), s = spring(p);
                        // The overshoot is a stretch from the feet, never a lift, so no cut edge shows.
                        final over = s - 1;
                        if (look[0] == dumbo) {
                          dy = 0;
                          turn = 0;
                          sx = sy = p == 0 ? 0 : .55 + .45 * s;
                          fade = (p * 5).clamp(0, 1);
                        } else {
                          dy = max(0, -over) * h * 1.5;
                          turn = max(0, -over) * (i.isEven ? .14 : -.14);
                        }
                        if (over > 0) {
                          sy += over * 1.1;
                          sx -= over * .6;
                        }
                      } else {
                        final p = (beat.value * 1.5 - i * .125).clamp(0.0, 1.0), up = sin(p * pi);
                        dy = -up * up * h * .13;
                        turn = sin(p * 2 * pi) * .035;
                        final squash = sin(p * 2 * pi) * .035;
                        sx = 1 - squash;
                        sy = 1 + squash;
                      }
                      return Transform(
                        alignment: Alignment.bottomCenter,
                        transform: Matrix4.translationValues(0, dy, 0)
                          ..rotateZ(turn)
                          ..scaleByDouble(sx, sy, 1, 1),
                        child: fade == 1 ? child : Opacity(opacity: fade, child: child),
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
