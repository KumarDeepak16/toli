import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/games/game.dart';

/// Runs a match by jumping to each wake time. Fails if it never ends.
Match run(Match m, {void Function(Match, int)? each}) {
  var now = 1000;
  m.begin(now);
  for (var i = 0; i < 20000 && m.phase != Phase.matchEnd; i++) {
    final at = m.wakeAt;
    expect(at, isNotNull, reason: '${m.kind} stuck in ${m.phase}');
    now = max(now, at!);
    m.wake(now);
    each?.call(m, now);
  }
  expect(m.phase, Phase.matchEnd);
  return m;
}

void main() {
  test('every game finishes: CPUs, idle people, mixes, all lengths', () {
    for (final g in games) {
      for (final n in [
        // Sharbat alone goes on for as long as the player likes.
        if (g.solo && g.kind != 'sort') 1,
        2,
        if (g.max > 2) ...[3, g.max],
      ]) {
        for (final best in [1, 3, 5, 7]) {
          for (var bots = 0; bots <= n; bots++) {
            for (final o
                in g.options.isEmpty
                    ? [<String, dynamic>{}]
                    : [
                        for (final v in g.options.values.first.$2) {g.options.keys.first: v},
                      ]) {
              final seats = [for (var i = 0; i < n; i++) 'p$i'];
              final m = run(
                Match(
                  id: 'x',
                  kind: g.kind,
                  bestOf: best,
                  opts: o,
                  seats: seats,
                  bots: {for (var i = 0; i < bots; i++) 'p$i': i % 3},
                  rng: Random(n * best + bots),
                ),
              );
              expect(m.round, lessThanOrEqualTo(best + 2));
              expect(m.matchWinners.every(seats.contains), isTrue);
            }
          }
        }
      }
    }
  });

  test('players leaving at any moment never wedge a match', () {
    for (final g in games.where((g) => g.max > 2)) {
      for (var seed = 0; seed < 60; seed++) {
        final r = Random(seed);
        final m = Match(id: 'x', kind: g.kind, bestOf: 3, opts: {}, seats: ['a', 'b', 'c', 'd'], bots: {'b': 1, 'd': 2}, rng: r);
        run(
          m,
          each: (m, now) {
            if (m.phase != Phase.matchEnd && r.nextInt(12) == 0) m.remove(m.seats[r.nextInt(m.seats.length)], now);
          },
        );
      }
    }
  });
}
