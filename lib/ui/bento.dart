import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../games/game.dart';
import 'art.dart';
import 'kit.dart';
import 'theme.dart';

/// All games as one block of tiles in four shapes. The pictures are big and run over the edge a little.
class Bento extends StatelessWidget {
  const Bento({super.key, required this.onTap, this.note});
  final ValueChanged<GameInfo> onTap;

  /// The small line under a name. The tagline when not given, which small tiles have no room for.
  final String Function(GameInfo g)? note;

  static const _gap = 9.0;

  /// Column, row, columns wide, rows high, on a grid of three by four.
  static const _place = {
    'ludo': (0, 0, 2, 2),
    'ulta': (2, 0, 1, 1),
    'doodle': (2, 1, 1, 1),
    'bingo': (0, 2, 1, 2),
    'rps': (1, 2, 2, 1),
    'ttt': (1, 3, 1, 1),
    'guess': (2, 3, 1, 1),
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      final w = (b.maxWidth - 2 * _gap) / 3, h = max(88.0, w * .78);
      return SizedBox(
        height: 4 * h + 3 * _gap,
        child: Stack(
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
      final color = C.game(g.kind), w = b.maxWidth, h = b.maxHeight, small = cols + rows == 2;
      final line = note?.call(g) ?? (g.live ? 'Live players' : (small ? null : g.tagline));
      final text = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(g.name, maxLines: 3, style: cols * rows == 4 ? T.display(30) : T.body(small ? 14.5 : (cols == 2 ? 16.5 : 18), weight: 740, height: 1.1)),
          if (line != null) Text(line, maxLines: 2, style: T.body(cols * rows == 4 ? 15 : 13, weight: 560, height: 1.2, color: C.deep(color, .62))),
        ],
      );
      // A quiet round spot behind the picture.
      Widget spot(double x, double y, double r) => Positioned(
        left: x - r,
        top: y - r,
        width: r * 2,
        height: r * 2,
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, color: C.tint(color, .5)),
        ),
      );
      Widget art(double x, double y, double size, [double angle = 0, String? kind]) => Positioned(
        left: x - size / 2,
        top: y - size / 2,
        child: Transform.rotate(
          angle: angle,
          child: GameArt(kind ?? g.kind, size: size),
        ),
      );
      return DecoratedBox(
        decoration: BoxDecoration(
          color: C.tint(color, .66),
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [BoxShadow(color: Color(0x0F2A2550), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Stack(
            children: [
              ...switch ((cols, rows)) {
                (2, 2) => [spot(w * .72, h * .72, h * .52), art(w * .69, h * .62, h * .86)],
                (1, 2) => [spot(w * .56, h * .76, w * .60), art(w * .55, h * .70, w * .96, .1)],
                (2, 1) => [
                  spot(w * .78, h * .8, h * .85),
                  art(w * .56, h * .66, h * .66, -.2, 'stone'),
                  art(w * .73, h * .56, h * .74, 0, 'paper'),
                  art(w * .90, h * .62, h * .74, .2, 'scissors'),
                ],
                _ => [spot(w * .72, h * .30, h * .42), art(w * .70, h * .34, h * .66)],
              },
              // Names sit in the corner away from the picture.
              Positioned(
                left: small ? 11 : 15,
                right: cols == 2 && rows == 1 ? w * .56 : 8,
                top: small || rows == 1 ? null : 13,
                bottom: small ? 9 : (rows == 1 ? 0 : null),
                height: cols == 2 && rows == 1 ? h : null,
                child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: text),
              ),
            ],
          ),
        ),
      );
    },
  );
}
