import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../core/app.dart';

/// Ink on soft light, and one bright colour per game.
abstract final class C {
  static const ink = Color(0xFF15141B), paper = Color(0xFFFFFFFF), mist = Color(0xFFF1F1F6), line = Color(0xFFE2E2EA), dim = Color(0xFF62616E);

  static const sun = Color(0xFFFFB020), pink = Color(0xFFF7508F), blue = Color(0xFF3B78FF), coral = Color(0xFFFF6040);
  static const green = Color(0xFF22B573), violet = Color(0xFF8B63F5), sky = Color(0xFF45B8F5), slate = Color(0xFF6C7086);
  static const teal = Color(0xFF1FC4B2), lime = Color(0xFF8FD14F);

  /// Ludo corners, clockwise.
  static const ludo = [coral, green, sun, blue];

  /// Same order as the rendered bodies.
  static const looks = [lime, sun, pink, blue, violet, coral, teal, slate];

  static Color game(String kind) => switch (kind) {
    'doodle' => sun,
    'bingo' => pink,
    'ttt' => blue,
    'rps' => coral,
    'ludo' => violet,
    'tower' => coral,
    'snakes' => green,
    'sort' => teal,
    _ => green,
  };

  /// Bingo changes its colour every round, the same on every phone.
  static Color round(String kind, String id, int round) =>
      kind != 'bingo' ? game(kind) : const [pink, violet, blue, Color(0xFF0FA396), coral, green][(id.codeUnits.fold(0, (a, b) => a + b) + round) % 6];

  /// Doodle pens, in the order strokes refer to them.
  static const pens = [
    ink, Color(0xFFE5342B), sun, Color(0xFF1FA45B), Color(0xFF2563EB), pink, violet, Color(0xFF8A5530), sky, paper, //
    Color(0xFFF2C39B), Color(0xFFFFE14A), Color(0xFF9BE15D), Color(0xFFFFB3CF), Color(0xFF9AA0AE), Color(0xFF1B2A6B),
    Color(0xFFFF8F86), Color(0xFF9C1C1C), Color(0xFFE07A10), Color(0xFF0D6B3C), Color(0xFFCDBBFF), Color(0xFF4C2DA6), Color(0xFFB3205C), Color(0xFF4F2F1A),
  ];

  static Color tint(Color c, [double t = .86]) => Color.lerp(c, paper, t)!;
  static Color deep(Color c, [double t = .28]) => Color.lerp(c, ink, t)!;
}

/// A surface with depth: lit from above, a darker foot below, a soft shadow.
/// [depth] is how far it stands up; 0 is pressed in.
BoxDecoration lit(Color c, {double radius = 20, double depth = 4, bool shadow = true, Color? ring}) {
  final h = HSLColor.fromColor(c), grey = h.saturation < .12 || h.lightness > .97;
  Color by(double d) => h.withLightness((h.lightness + d).clamp(0, 1)).toColor().withValues(alpha: c.a);
  final foot = grey ? Color.lerp(c, const Color(0xFF2A2550), .20)! : by(-.15);
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: grey ? [by(.06), c, Color.lerp(c, const Color(0xFF2A2550), .05)!] : [by(.11), c, by(-.035)],
      stops: const [0, .55, 1],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: ring ?? (grey ? const Color(0xFFFFFFFF) : const Color(0x59FFFFFF)), width: ring == null ? 1.2 : 3),
    // None when pressed in: it would show through see-through colours.
    boxShadow: [
      if (depth > 0) BoxShadow(color: foot, offset: Offset(0, depth)),
      if (depth > 0 && shadow)
        BoxShadow(
          color: (grey ? const Color(0xFF2A2550) : foot).withValues(alpha: grey ? .14 : .34),
          blurRadius: 4 + depth * 2.5,
          offset: Offset(0, depth * 2),
        ),
    ],
  );
}

/// Anek Latin in two voices: a confident one for titles, a quiet one for the rest.
abstract final class T {
  static TextStyle display(double size, {Color color = C.ink, double height = 1.08}) => TextStyle(
    fontFamily: 'Anek',
    fontSize: size * .86,
    height: height,
    color: color,
    letterSpacing: -size * .016,
    decoration: TextDecoration.none,
    fontVariations: const [FontVariation('wdth', 104), FontVariation('wght', 700)],
  );
  static TextStyle body(double size, {Color color = C.ink, double weight = 480, double height = 1.3}) => TextStyle(
    fontFamily: 'Anek',
    decoration: TextDecoration.none,
    fontSize: size,
    height: height,
    color: color,
    fontVariations: [const FontVariation('wdth', 100), FontVariation('wght', weight)],
  );

  /// Digits that change in place keep their width.
  static TextStyle count(double size, {Color color = C.ink}) =>
      display(size, color: color, height: 1).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

abstract final class Ease {
  static const out = Cubic(.23, 1, .32, 1), inOut = Cubic(.77, 0, .175, 1), pop = Cubic(.34, 1.4, .64, 1);
  static const fast = Duration(milliseconds: 160), base = Duration(milliseconds: 240), slow = Duration(milliseconds: 420);
}

ThemeData theme() => ThemeData(
  scaffoldBackgroundColor: C.paper,
  colorScheme: const ColorScheme.light(primary: C.ink, onPrimary: C.paper, surface: C.paper, onSurface: C.ink, error: C.coral),
  fontFamily: 'Anek',
  splashFactory: NoSplash.splashFactory,
  highlightColor: Colors.transparent,
  textSelectionTheme: TextSelectionThemeData(cursorColor: C.ink, selectionColor: C.sun.withValues(alpha: .4), selectionHandleColor: C.ink),
);

/// Screens rise a little and fade. With calm motion they only fade.
Route<R> screen<R>(Widget child) => PageRouteBuilder<R>(
  transitionDuration: const Duration(milliseconds: 280),
  reverseTransitionDuration: const Duration(milliseconds: 200),
  pageBuilder: (_, _, _) => child,
  transitionsBuilder: (_, a, _, c) {
    final t = CurvedAnimation(parent: a, curve: Ease.out, reverseCurve: Ease.out.flipped);
    final fade = FadeTransition(opacity: t, child: c);
    return Calm.on.value
        ? fade
        : SlideTransition(
            position: Tween(begin: const Offset(0, .04), end: Offset.zero).animate(t),
            child: fade,
          );
  },
);

/// One flat colour with one big quiet circle. No gradients: the characters
/// carry the colour, the screen stays calm.
class Backdrop extends StatelessWidget {
  const Backdrop(this.color, {super.key, required this.child, this.strong = false});
  final Color color;
  final Widget child;

  /// Games sit in their colour, quiet screens only hint at it.
  final bool strong;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: ColorTween(end: strong ? C.tint(color, .62) : C.tint(color, .90)),
    duration: Ease.slow,
    builder: (_, c, child) => CustomPaint(painter: _Ground(c!), child: child),
    child: RepaintBoundary(child: child),
  );
}

class _Ground extends CustomPainter {
  _Ground(this.c);
  final Color c;
  @override
  void paint(Canvas canvas, Size s) => canvas
    ..drawRect(Offset.zero & s, Paint()..color = c)
    ..drawCircle(Offset(s.width * .92, s.height * .06), s.shortestSide * .62, Paint()..color = C.tint(c, .30));
  @override
  bool shouldRepaint(_Ground o) => o.c != c;
}

/// A sheet of glass. Real blur is only used where things scroll underneath,
/// because blur is the most expensive thing a cheap phone can be asked to do.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 28,
    this.pad = EdgeInsets.zero,
    this.blur = false,
    this.tint = C.paper,
    this.fill = .64,
    this.glow,
  });
  final Widget child;
  final double radius, fill;
  final EdgeInsets pad;
  final bool blur;
  final Color tint;

  /// Fills the card with a flat tint of this colour instead of white.
  final Color? glow;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius), soft = blur && !Calm.on.value;
    final body = Container(
      padding: pad,
      decoration: BoxDecoration(
        borderRadius: r,
        border: Border.all(color: const Color(0xD9FFFFFF), width: 1.2),
        color: glow == null ? tint.withValues(alpha: soft ? fill : fill + .14) : C.tint(glow!, .66),
      ),
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [const BoxShadow(color: Color(0x0F2A2550), blurRadius: 18, offset: Offset(0, 6), blurStyle: BlurStyle.outer)],
      ),
      child: soft
          ? ClipRRect(
              borderRadius: r,
              child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14), child: body),
            )
          : body,
    );
  }
}
