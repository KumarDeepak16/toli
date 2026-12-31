import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/games/arcade.dart';

void main() {
  Arcade running(String kind, {List<String> seats = const ['a', 'b', 'c']}) {
    final g = Arcade([...seats], Random(1), kind, humans: {...seats})..start(0);
    for (final s in seats) {
      g.act(s, {'ready': true}, 0);
    }
    g.timeout(0);
    expect(g.step, 'run');
    return g;
  }

  test('nobody starts before everyone has loaded, and a slow phone cannot hold it up for ever', () {
    final g = Arcade(['a', 'b', 'cpu'], Random(1), 'tower', humans: {'a', 'b'})..start(0);
    g.act('a', {'ready': true}, 10);
    expect(g.step, 'load');
    expect(g.act('a', {'score': 50}, 10), isNull);
    expect(g.scores, isEmpty, reason: 'nothing counts before the start');
    g.act('b', {'ready': true}, 20);
    expect((g.step, g.deadline), ('go', 20 + Arcade.countMs));

    final slow = Arcade(['a', 'b'], Random(1), 'tower', humans: {'a', 'b'})..start(0);
    expect(slow.deadline, Arcade.loadMs);
    slow.timeout(Arcade.loadMs);
    expect(slow.step, 'go');
  });

  test('the last one running plays on, even when far ahead, and the best score wins', () {
    final g = running('tower');
    g.act('a', {'score': 100, 'over': true}, 1);
    g.act('b', {'score': 300, 'over': true}, 1);
    g.act('c', {'score': 900}, 1);
    expect(g.winners, isNull, reason: 'c is ahead and still building');
    g.act('c', {'score': 950, 'over': true}, 1);
    expect(g.winners, ['c']);
  });

  test('without a limit only silence ends a round, with one the clock does', () {
    final g = running('tower')..act('a', {'score': 64}, 5000);
    expect(g.deadline, 5000 + Arcade.idleMs, reason: 'every floor gives new time');
    g.timeout(5000 + Arcade.idleMs);
    expect(g.winners, ['a']);
    final short = Arcade(['a', 'b'], Random(1), 'tower', secs: 90)..start(0);
    short.timeout(0);
    expect(short.deadline, 90000);
    short.act('a', {'score': 64}, 5000);
    expect(short.deadline, 90000);
    expect((running('tower')..timeout(1)).winners, isEmpty, reason: 'all equal is a tie');
  });

  test('without a limit on lives a long break is fine', () {
    final g = Arcade(['a'], Random(1), 'tower', endless: true, humans: {'a'})
      ..start(0)
      ..act('a', {'ready': true}, 0)
      ..timeout(0)
      ..act('a', {'score': 50}, 1000);
    expect(g.deadline, 1000 + 10 * Arcade.idleMs);
    g.act('a', {'score': 50, 'over': true}, 2000);
    expect(g.winners, isNotNull);
  });

  test('scores never fall and nonsense is refused', () {
    final g = running('tower')
      ..act('a', {'score': 75}, 1)
      ..act('a', {'score': 25}, 1);
    expect(g.scores['a'], 75);
    for (final bad in [-1, 'many', null, Arcade.most + 1, 1.5]) {
      expect(g.act('a', {'score': bad}, 1), isNotNull, reason: '$bad');
    }
  });

  test('someone leaving while the others wait does not block the start or the end', () {
    final g = Arcade(['a', 'b', 'c'], Random(1), 'tower', humans: {'a', 'b', 'c'})..start(0);
    g
      ..act('a', {'ready': true}, 1)
      ..act('b', {'ready': true}, 1)
      ..remove('c', 2);
    expect(g.step, 'go');
    g
      ..timeout(3)
      ..act('a', {'score': 10}, 4)
      ..remove('b', 5)
      ..act('a', {'score': 10, 'over': true}, 6);
    expect(g.winners, isNotNull, reason: 'the match names whoever is left');
  });

  test('stronger CPUs score more', () {
    double run(int level, String kind) {
      var sum = 0;
      for (var s = 0; s < 80; s++) {
        final g = Arcade(['x', 'y'], Random(s), kind)..start(0);
        g.timeout(0);
        for (var i = 0; i < 90; i++) {
          if (g.bot('x', level) case final m? when g.winners == null) g.act('x', m, i);
        }
        sum += g.scores['x']!;
      }
      return sum / 80;
    }

    for (final k in Arcade.kinds) {
      expect([run(0, k), run(1, k), run(2, k)], orderedEquals([run(0, k), run(1, k), run(2, k)]..sort()), reason: k);
    }
  });
}
