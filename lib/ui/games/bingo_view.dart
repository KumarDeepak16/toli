import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/bingo.dart';
import '../../games/game.dart';
import '../../net/room.dart';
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
    final lines = (g['lines'] as Map).cast<String, int>();
    final done = <int>{
      if (board != null)
        for (final l in Bingo.lines)
          if (l.every((i) => marks.contains(board[i]))) ...l,
    };
    final mine = isMyTurn(m, room), tight = MediaQuery.sizeOf(context).height < 640;

    if (board == null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Status('Watching', sub: 'Numbers called so far'),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [for (final n in called) _Ball(n, 48)]),
        ],
      );
    }
    return Column(
      children: [
        if (setup)
          Status(locked ? 'Card locked' : 'Your card', sub: locked ? 'Waiting for the others' : 'Tap two numbers to swap them')
        else
          Row(
            children: [
              AnimatedSwitcher(
                duration: Ease.base,
                transitionBuilder: (c, a) => ScaleTransition(
                  scale: Tween(begin: .7, end: 1.0).animate(CurvedAnimation(parent: a, curve: Ease.pop)),
                  child: FadeTransition(opacity: a, child: c),
                ),
                child: called.isEmpty
                    ? const SizedBox(width: 52, height: 52, key: ValueKey(0))
                    : _Ball(called.last, tight ? 50 : 72, key: ValueKey(called.last)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Status(
                  m.phase != Phase.play
                      ? 'Bingo!'
                      : fast
                      ? 'Find it, tap it'
                      : mine
                      ? 'Call a number'
                      : '${nameOf(room, g['turn'] as String)} is calling',
                ),
              ),
            ],
          ),
        const SizedBox(height: 10),
        if (!setup) ...[_Letters(lines[me] ?? 0, tight: tight), const SizedBox(height: 8)],
        Board(
          child: Column(
            children: [
              for (var r = 0; r < 5; r++)
                Expanded(
                  child: Row(
                    children: [
                      for (var c = 0; c < 5; c++)
                        Expanded(
                          child: _Num(
                            board[r * 5 + c],
                            marked: marks.contains(board[r * 5 + c]),
                            line: done.contains(r * 5 + c),
                            picked: _first == r * 5 + c,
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
        const SizedBox(height: 10),
        if (setup)
          Row(
            children: [
              Expanded(
                child: Pill('Shuffle', icon: SolarIconsBold.shuffle, color: C.paper, onTap: locked ? null : () => room.act({'shuffle': true})),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Pill('Lock card', icon: SolarIconsBold.lockKeyhole, onTap: locked ? null : () => room.act({'ready': true})),
              ),
            ],
          )
        else
          SizedBox(
            height: 38,
            child: Center(
              child: ListView(
                scrollDirection: Axis.horizontal,
                shrinkWrap: true,
                children: [
                  for (final e in lines.entries)
                    if (e.key != me)
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        decoration: BoxDecoration(color: const Color(0x66FFFFFF), borderRadius: BorderRadius.circular(18)),
                        child: Text('${nameOf(room, e.key)}: ${e.value.clamp(0, 5)} of 5 lines', style: T.body(15, weight: 650)),
                      ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// B I N G O, one letter struck per finished line.
class _Letters extends StatelessWidget {
  const _Letters(this.n, {required this.tight});
  final int n;
  final bool tight;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$n of 5 lines',
    excludeSemantics: true,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final (i, l) in 'BINGO'.split('').indexed)
          AnimatedScale(
            scale: i < n ? 1.06 : 1,
            duration: Ease.slow,
            curve: Ease.pop,
            child: AnimatedContainer(
              duration: Ease.base,
              width: 46,
              height: tight ? 30 : 42,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: i < n ? C.ink : const Color(0x40FFFFFF), borderRadius: BorderRadius.circular(15)),
              child: Text(l, style: T.display(tight ? 18 : 23, color: i < n ? C.genda : C.ink)),
            ),
          ),
      ],
    ),
  );
}

class _Ball extends StatelessWidget {
  const _Ball(this.n, this.size, {super.key});
  final int n;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(center: Alignment(-.4, -.5), colors: [Color(0xFFC9B4FF), C.jamun]),
    ),
    child: Container(
      width: size * .64,
      height: size * .64,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: C.paper, shape: BoxShape.circle),
      child: Text('$n', style: T.display(size * .36)),
    ),
  );
}

class _Num extends StatelessWidget {
  const _Num(this.n, {required this.marked, required this.line, required this.picked, required this.hot, required this.onTap});
  final int n;
  final bool marked, line, picked, hot;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(3),
    child: Tap(
      sound: null,
      scale: .92,
      onTap: onTap,
      label: '$n${marked ? ', marked' : ''}',
      child: AnimatedContainer(
        duration: Ease.base,
        curve: Ease.out,
        decoration: BoxDecoration(
          color: line
              ? C.ink
              : marked
              ? C.genda
              : C.paper,
          borderRadius: BorderRadius.circular(marked ? 40 : 18),
          border: Border.all(
            width: 3,
            color: picked
                ? C.ink
                : hot
                ? C.jamun
                : Colors.transparent,
          ),
        ),
        alignment: Alignment.center,
        child: Text('$n', style: T.count(24, color: line ? C.genda : C.ink)),
      ),
    ),
  );
}
