import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../games/game.dart';
import 'art.dart';
import 'kit.dart';
import 'theme.dart';

/// Every game at one glance: white cards side by side, each with its thing leaning out of a pool of its colour.
class GameGrid extends StatelessWidget {
  const GameGrid({super.key, required this.onTap});
  final ValueChanged<GameInfo> onTap;

  static const _gap = 10.0, _height = 86.0;

  static String _who(GameInfo g) => g.max == 2 ? '2 players' : '${g.solo ? 1 : 2} to ${g.max}';

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      final cols = max(2, b.maxWidth ~/ 240), w = (b.maxWidth - (cols - 1) * _gap) / cols;
      return Wrap(
        spacing: _gap,
        runSpacing: _gap + 6,
        children: [
          for (final (i, g) in games.indexed)
            SizedBox(
              // A hair less, so rounding never pushes the last one down.
              width: w - .01,
              height: _height,
              child: Rise(
                index: i + 1,
                child: Tap(label: '${g.name}. ${g.tagline}. ${_who(g)}', onTap: () => onTap(g), child: _card(g, w)),
              ),
            ),
        ],
      );
    },
  );

  Widget _card(GameInfo g, double w) {
    final color = C.game(g.kind), art = min(86.0, w * .47) * (g.kind == 'rps' ? .84 : 1);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: DecoratedBox(decoration: lit(C.paper, radius: 26))),
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: Stack(
              children: [
                Positioned(
                  // Its edge stays clear of the name.
                  left: w * .56,
                  top: 43 - w * .4,
                  child: Container(
                    width: w * .8,
                    height: w * .8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.tint(color, .45), color]),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: g.kind == 'rps' ? 12 : 4,
          bottom: g.kind == 'rps' ? 10 : 5,
          child: GameArt(g.kind, size: art),
        ),
        Positioned(
          left: 14,
          top: 0,
          bottom: 0,
          width: w * .56 - 18,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(g.name, maxLines: 3, overflow: TextOverflow.ellipsis, style: T.body(w < 165 ? 14.5 : 16, weight: 740, height: 1.08)),
              const SizedBox(height: 4),
              Text(_who(g), maxLines: 1, style: T.body(12.5, weight: 620, height: 1.2, color: C.deep(color, .4))),
            ],
          ),
        ),
      ],
    );
  }
}
