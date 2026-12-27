import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/bingo.dart';
import '../../games/game.dart';
import '../../net/room.dart';
import '../art.dart';
import '../game_screen.dart';
import '../kit.dart';
import '../theme.dart';

class BingoView extends StatefulWidget {
  const BingoView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;
  @override
  State<BingoView> createState() => _BingoViewState();
}

class _BingoViewState extends State<BingoView> {
  int? _first;

  void _tap(int i, List<int> board, Json g) {
    final m = widget.m, room = widget.room;
    if (m.phase != Phase.play) return;
    if (g['setup'] == true) {
      if ((g['ready'] as List).contains(room.me.id)) return nope('Your card is locked');
      if (_first == null) return setState(() => _first = i);
      if (_first != i) {
        room.act({'a': _first, 'b': i});
        Sound.play('pop', .5);
      }
      return setState(() => _first = null);
    }
    final n = board[i], called = (g['called'] as List).contains(n);
    if (g['fast'] == true) {
      if (!called) return nope('$n has not been called');
      if (!(g['marks'] as List).contains(n)) {
        Sound.play('place', .6);
        room.act({'n': n});
      }
      return;
    }
    if (called) return nope('$n was already called');
    if (!isMyTurn(m, room)) return nope('Not your turn yet');
    room.act({'n': n});
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m, room = widget.room, g = m.g!, me = room.me.id;
    final board = (g['board'] as List?)?.cast<int>();
    final marks = (g['marks'] as List).cast<int>().toSet(), called = (g['called'] as List).cast<int>();
    final setup = g['setup'] == true, fast = g['fast'] == true, locked = (g['ready'] as List).contains(me);
    final lines = g['lines'] as int;
    final done = <int>{
      if (board != null)
        for (final l in Bingo.lines)
          if (l.every((i) => marks.contains(board[i]))) ...l,
    };
    final mine = isMyTurn(m, room);

    final tone = C.round(m.kind, m.id, m.round);
    if (board == null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Status('Watching', sub: 'Numbers called so far'),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [for (final n in called) _Ball(n, 48, tone)]),
        ],
      );
    }
    return LayoutBuilder(
      builder: (_, box) {
        // The board takes what the short rows above and below leave over.
        final side = min(box.maxWidth, box.maxHeight - (setup ? 122 : 167));
        return Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SizedBox(
              height: 62,
              child: setup
                  ? Status(locked ? 'Card locked' : 'Your card', sub: locked ? 'Waiting for the others' : 'Tap two numbers to swap them')
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: Ease.base,
                          transitionBuilder: (c, a) => ScaleTransition(
                            scale: Tween(begin: .6, end: 1.0).animate(CurvedAnimation(parent: a, curve: Ease.pop)),
                            child: FadeTransition(opacity: a, child: c),
                          ),
                          child: called.isEmpty ? const GameArt('bingo', key: ValueKey(0), size: 58) : _Ball(called.last, 60, tone, key: ValueKey(called.last)),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Status(
                            m.phase != Phase.play
                                ? 'Bingo!'
                                : (fast ? 'Find it, tap it' : (mine ? 'Call a number' : '${nameOf(room, g['turn'] as String)} is calling')),
                          ),
                        ),
                      ],
                    ),
            ),
            // B I N G O has its own line, away from the card.
            if (!setup) SizedBox(width: min(side, 340), height: 46, child: _Letters(lines)),
            AnimatedScale(
              // The card steps forward when it is your call and rests when it is not.
              scale: setup || fast || mine || m.phase != Phase.play ? 1 : .95,
              duration: Ease.slow,
              curve: Ease.out,
              child: SizedBox(
                width: side,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var r = 0; r < 5; r++)
                      SizedBox(
                        height: side / 5,
                        child: Row(
                          children: [
                            for (var c = 0; c < 5; c++)
                              Expanded(
                                child: _Num(
                                  board[r * 5 + c],
                                  color: tone,
                                  marked: marks.contains(board[r * 5 + c]),
                                  line: done.contains(r * 5 + c),
                                  picked: _first == r * 5 + c,
                                  awake: setup || fast || mine || m.phase != Phase.play,
                                  hot: fast && called.contains(board[r * 5 + c]) && !marks.contains(board[r * 5 + c]),
                                  onTap: () => _tap(r * 5 + c, board, g),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 58,
              child: setup
                  ? Row(
                      children: [
                        Expanded(
                          child: Pill('Shuffle', icon: SolarIconsBold.shuffle, color: C.paper, onTap: locked ? null : () => room.act({'shuffle': true})),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Pill('Lock card', icon: SolarIconsBold.lockKeyhole, onTap: locked ? null : () => room.act({'ready': true})),
                        ),
                      ],
                    )
                  : _Trail(called),
            ),
          ],
        );
      },
    );
  }
}

/// The latest calls, newest in the middle of attention on the left.
class _Trail extends StatelessWidget {
  const _Trail(this.called);
  final List<int> called;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      final n = (b.maxWidth / 42).floor(), past = called.reversed.skip(1).take(n).toList();
      return Semantics(
        label: past.isEmpty ? 'No earlier numbers' : 'Earlier numbers ${past.join(', ')}',
        excludeSemantics: true,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (i, x) in past.indexed)
              Container(
                width: 34,
                height: 34,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: C.paper.withValues(alpha: max(.25, .9 - i * .1)),
                  shape: BoxShape.circle,
                ),
                child: Text('$x', style: T.count(17)),
              ),
          ],
        ),
      );
    },
  );
}

/// B I N G O sits on top of the five columns, one letter struck per finished line.
class _Letters extends StatelessWidget {
  const _Letters(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$n of 5 lines',
    excludeSemantics: true,
    child: Row(
      children: [
        for (final (i, l) in 'BINGO'.split('').indexed)
          Expanded(
            child: AnimatedContainer(
              duration: Ease.base,
              margin: const EdgeInsets.all(3),
              alignment: Alignment.center,
              decoration: lit(i < n ? C.sun : const Color(0x66FFFFFF), radius: 13, depth: i < n ? 3 : 0, shadow: false),
              child: Text(l, style: T.display(23, color: C.ink)),
            ),
          ),
      ],
    ),
  );
}

class _Ball extends StatelessWidget {
  const _Ball(this.n, this.size, this.color, {super.key});
  final Color color;
  final int n;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    child: Container(
      width: size * .62,
      height: size * .62,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: C.paper, shape: BoxShape.circle),
      child: Text('$n', style: T.count(size * .38)),
    ),
  );
}

class _Num extends StatelessWidget {
  const _Num(
    this.n, {
    required this.color,
    required this.marked,
    required this.line,
    required this.picked,
    required this.hot,
    required this.awake,
    required this.onTap,
  });
  final int n;
  final bool marked, line, picked, hot;
  final Color color;

  /// False while someone else is calling: open numbers go quiet.
  final bool awake;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color bg, fg;
    if (line) {
      (bg, fg) = (C.sun, C.ink);
    } else if (marked) {
      (bg, fg) = (color, C.paper);
    } else {
      (bg, fg) = awake ? (C.paper, C.ink) : (const Color(0x80FFFFFF), const Color(0x8015141B));
    }
    // One shape for every state. Only colour, edge and height change.
    final raised = awake && !marked && !line;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Tap(
        sound: null,
        scale: .93,
        onTap: onTap,
        label: '$n${marked ? ', marked' : ''}',
        child: AnimatedContainer(
          duration: Ease.base,
          curve: Ease.out,
          margin: EdgeInsets.only(bottom: raised ? 4 : 0, top: raised ? 0 : 4),
          decoration: lit(bg, radius: 16, depth: raised ? 4 : 0, shadow: false, ring: picked || hot ? C.violet : null),
          alignment: Alignment.center,
          child: FittedBox(
            child: Text('$n', style: T.count(28, color: fg)),
          ),
        ),
      ),
    );
  }
}
