import 'package:material_ui/material_ui.dart';

/// White paper, ink, and five pigments named after things you see on an
/// Indian street. Each game owns one pigment.
abstract final class C {
  static const ink = Color(0xFF17161C), paper = Color(0xFFFFFFFF), mist = Color(0xFFF3F3F7), line = Color(0xFFE4E4EB), dim = Color(0xFF6A6975);

  static const genda = Color(0xFFFFB320); // marigold
  static const rani = Color(0xFFF7508F); // rani pink
  static const mor = Color(0xFF3B78FF); // peacock
  static const mirch = Color(0xFFFF5A3A); // red chilli
  static const tota = Color(0xFF2FBF71); // parrot
  static const jamun = Color(0xFF8B63F5); // java plum
  static const aasman = Color(0xFF55C4F0); // sky
  static const chai = Color(0xFFC98B5C);

  static const looks = [genda, rani, mor, mirch, tota, jamun, aasman, chai];

  static Color game(String kind) => switch (kind) {
    'doodle' => genda,
    'bingo' => rani,
    'ttt' => mor,
    'rps' => mirch,
    _ => tota,
  };

  /// Doodle pens, in the order strokes refer to them.
  static const pens = [ink, Color(0xFFE5342B), genda, Color(0xFF1FA45B), Color(0xFF2563EB), rani, jamun, Color(0xFF8A5530), aasman, paper];

  static Color tint(Color c, [double t = .86]) => Color.lerp(c, paper, t)!;
  static Color deep(Color c, [double t = .28]) => Color.lerp(c, ink, t)!;
}

/// Anek Latin, drawn by Ek Type in Mumbai. Wide and heavy for headlines,
/// normal width for everything else.
abstract final class T {
  static TextStyle display(double size, {Color color = C.ink, double height = 1.0}) => TextStyle(
    fontFamily: 'Anek',
    fontSize: size,
    height: height,
    color: color,
    letterSpacing: -size * .022,
    decoration: TextDecoration.none,
    fontVariations: const [FontVariation('wdth', 118), FontVariation('wght', 800)], //
  );
  static TextStyle body(double size, {Color color = C.ink, double weight = 500, double height = 1.3}) => TextStyle(
    fontFamily: 'Anek',
    decoration: TextDecoration.none,
    fontSize: size,
    height: height,
    color: color,
    fontVariations: [const FontVariation('wdth', 100), FontVariation('wght', weight)], //
  );

  /// Digits that change in place keep their width.
  static TextStyle count(double size, {Color color = C.ink}) => display(size, color: color).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

abstract final class Ease {
  static const out = Cubic(.23, 1, .32, 1), inOut = Cubic(.77, 0, .175, 1), pop = Cubic(.34, 1.4, .64, 1);
  static const fast = Duration(milliseconds: 160), base = Duration(milliseconds: 240), slow = Duration(milliseconds: 420);
}

ThemeData theme() => ThemeData(
  scaffoldBackgroundColor: C.paper,
  colorScheme: const ColorScheme.light(primary: C.ink, onPrimary: C.paper, surface: C.paper, onSurface: C.ink, error: C.mirch),
  fontFamily: 'Anek',
  splashFactory: NoSplash.splashFactory,
  highlightColor: Colors.transparent,
  textSelectionTheme: TextSelectionThemeData(cursorColor: C.ink, selectionColor: C.genda.withValues(alpha: .4), selectionHandleColor: C.ink),
);

/// Screens rise a little and fade. With calm motion they only fade.
Route<R> screen<R>(Widget child, {bool calm = false}) => PageRouteBuilder<R>(
  transitionDuration: const Duration(milliseconds: 280),
  reverseTransitionDuration: const Duration(milliseconds: 200),
  pageBuilder: (_, _, _) => child,
  transitionsBuilder: (_, a, _, c) {
    final t = CurvedAnimation(parent: a, curve: Ease.out, reverseCurve: Ease.out.flipped);
    final fade = FadeTransition(opacity: t, child: c);
    return calm
        ? fade
        : SlideTransition(
            position: Tween(begin: const Offset(0, .04), end: Offset.zero).animate(t),
            child: fade,
          );
  },
);
