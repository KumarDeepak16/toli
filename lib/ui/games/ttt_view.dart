import 'package:material_ui/material_ui.dart';

import '../../games/game.dart';
import '../../net/room.dart';
import '../art.dart';
import '../game_screen.dart';
import '../kit.dart';
import '../theme.dart';

class TttView extends StatelessWidget {
  const TttView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;

  @override
  Widget build(BuildContext context) {
    final g = m.g!, board = (g['board'] as List).cast<int>(), line = (g['line'] as List?)?.cast<int>();
    final mine = isMyTurn(m, room), turn = g['turn'] as String;
    final playing = m.all.contains(room.me.id), iAmX = g['x'] == room.me.id;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Status(
          m.phase != Phase.play
              ? 'Round over'
              : mine
              ? 'Your move'
              : '${nameOf(room, turn)} is thinking',
          sub: playing ? 'You are ${iAmX ? 'X' : 'O'}' : 'You are watching',
        ),
        const SizedBox(height: 14),
        Board(
          child: Column(
            children: [
              for (var r = 0; r < 3; r++)
                Expanded(
                  child: Row(
                    children: [
                      for (var c = 0; c < 3; c++)
                        Expanded(
                          child: _Cell(
                            board[r * 3 + c],
                            index: r * 3 + c,
                            win: line?.contains(r * 3 + c) ?? false,
                            dim: line != null && !line.contains(r * 3 + c),
                            onTap: () => !playing || m.phase != Phase.play
                                ? null
                                : !mine
                                ? nope('Not your turn yet')
                                : board[r * 3 + c] >= 0
                                ? nope('That square is taken')
                                : room.act({'i': r * 3 + c}),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.v, {required this.index, required this.win, required this.dim, required this.onTap});
  final int v, index;
  final bool win, dim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(5),
    child: Tap(
      sound: null,
      scale: .94,
      onTap: onTap,
      label:
          'Row ${index ~/ 3 + 1}, column ${index % 3 + 1}, ${v < 0
              ? 'empty'
              : v == 0
              ? 'X'
              : 'O'}',
      child: AnimatedContainer(
        duration: Ease.base,
        curve: Ease.out,
        decoration: BoxDecoration(
          color: win
              ? C.genda
              : dim
              ? const Color(0xB3FFFFFF)
              : C.paper,
          borderRadius: BorderRadius.circular(30),
        ),
        child: v < 0
            ? const SizedBox.expand()
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: .5, end: win ? 1.08 : 1),
                duration: const Duration(milliseconds: 320),
                curve: Ease.pop,
                builder: (_, s, child) => Transform.scale(
                  scale: s,
                  child: Transform.rotate(angle: (1 - s.clamp(0, 1)) * (v == 0 ? -1.2 : 1.2), child: child),
                ),
                child: AnimatedOpacity(
                  opacity: dim ? .4 : 1,
                  duration: Ease.base,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: CustomPaint(size: Size.infinite, painter: MarkPainter(v)),
                  ),
                ),
              ),
      ),
    ),
  );
}

/// X is ink, O is chilli red. Different shapes too, so colour is never the only cue.
class MarkPainter extends CustomPainter {
  MarkPainter(this.v);
  final int v;
  @override
  void paint(Canvas canvas, Size size) => v == 0 ? ArtPainter('x').paint(canvas, size) : ArtPainter('oo').paint(canvas, size);
  @override
  bool shouldRepaint(MarkPainter o) => o.v != v;
}
