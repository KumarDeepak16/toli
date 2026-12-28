import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../games/game.dart';
import 'art.dart';
import 'kit.dart';
import 'theme.dart';

/// All games as one block of tiles in four shapes: a colour, a name, and the thing itself standing in it.
class Bento extends StatelessWidget {
  const Bento({super.key, required this.onTap, this.note});
  final ValueChanged<GameInfo> onTap;

  /// A small line under a name. Without it the tile is just the name.
  final String Function(GameInfo g)? note;

  static const _gap = 10.0, _rows = 6;

  /// Column, row, columns wide, rows high, on a grid of three by six.
  static const _place = {
    'ludo': (0, 0, 2, 2),
    'tower': (2, 0, 1, 2),
    'ulta': (0, 2, 1, 1),
    'doodle': (1, 2, 1, 1),
    '2048': (2, 2, 1, 1),
    'maze': (0, 3, 2, 1),
    'bingo': (2, 3, 1, 2),
    'hexgl': (0, 4, 2, 1),
    'ttt': (0, 5, 1, 1),
    'rps': (1, 5, 1, 1),
    'guess': (2, 5, 1, 1),
  };

  /// Names a small tile has room for.
  static const _short = {'rps': 'Stone Paper', 'guess': 'Guess it'};

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      final w = (b.maxWidth - 2 * _gap) / 3, h = max(98.0, w * .94);
      return SizedBox(
        height: _rows * h + (_rows - 1) * _gap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (i, g) in games.indexed)
              if (_place[g.kind] case (final x, final y, final cols, final rows)?)
                Positioned(
                  left: x * (w + _gap),
                  top: y * (h + _gap),
                  width: cols * w + (cols - 1) * _gap,
                  height: rows * h + (rows - 1) * _gap,
                  child: Rise(
                    index: i + 1,
                    child: Tap(
                      label: '${g.name}. ${note?.call(g) ?? g.tagline}${g.live ? '. Live players only' : ''}',
                      onTap: () => onTap(g),
                      child: _tile(g, cols, rows),
                    ),
                  ),
                ),
          ],
        ),
      );
    },
  );

  Widget _tile(GameInfo g, int cols, int rows) => LayoutBuilder(
    builder: (_, b) {
      final color = C.game(g.kind), w = b.maxWidth, h = b.maxHeight, small = cols * rows == 1, line = note?.call(g);
      // Middle of the picture, its size, and how far it leans.
      final (x, y, size, lean) = switch ((cols, rows)) {
        (2, 2) => (w * .57, h * .385, h * .76, 0.0),
        (1, 2) => (w * .52, h * .42, w * (g.kind == 'bingo' ? .96 : 1.12), .06),
        (2, 1) => (w * .66, h * .47, h * 1.24, 0.0),
        _ => (w * .5, h * (line == null ? .39 : .33), h * (line == null ? .68 : .56) * (g.kind == 'rps' ? .84 : 1), 0.0),
      };
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.tint(color, .80), C.tint(color, .56)]),
          borderRadius: BorderRadius.circular(small ? 26 : 32),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // It stands on the tile: a soft shadow at its foot.
            Positioned(
              left: x - size * .32,
              top: min(y + size * .33, h - size * .15),
              width: size * .64,
              height: size * .13,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.elliptical(size * .32, size * .065)),
                  gradient: RadialGradient(colors: [C.deep(color, .3).withValues(alpha: .34), C.deep(color, .3).withValues(alpha: 0)], radius: 2.4),
                ),
              ),
            ),
            Positioned(
              left: x - size / 2,
              top: y - size / 2,
              child: Transform.rotate(
                angle: lean,
                child: GameArt(g.kind, size: size),
              ),
            ),
            Positioned(
              left: small ? 12 : 16,
              right: 8,
              bottom: small ? 10 : 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      small ? _short[g.kind] ?? g.name : g.name,
                      maxLines: 1,
                      style: cols * rows == 4 ? T.display(29) : T.body(small ? 15 : 18, weight: 720, height: 1.1),
                    ),
                  ),
                  if (line != null) Text(line, maxLines: 1, style: T.body(12.5, weight: 540, height: 1.2, color: C.deep(color, .6))),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
