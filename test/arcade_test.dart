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

  test('the last one running wins at once when ahead, else has to pass the best', () {
    final g = running('tower');
    g.act('a', {'score': 100, 'over': true}, 1);
    g.act('b', {'score': 300, 'over': true}, 1);
    expect(g.winners, isNull, reason: 'c is still behind');
    g.act('c', {'score': 200}, 1);
    expect(g.winners, isNull);
    g.act('c', {'score': 301}, 1);
    expect(g.winners, ['c']);
  });

  test('the first one out of the maze wins at once, and a CPU gets there too', () {
    final g = running('maze')..act('a', {'score': 990}, 1);
    expect(g.winners, isNull);
    g.act('b', {'score': Arcade.lap, 'over': true}, 1);
    expect(g.winners, ['b']);
    for (final level in [0, 1, 2]) {
      final c = Arcade(['a', 'cpu'], Random(1), 'maze', humans: {'a'}, level: level)
        ..start(0)
        ..timeout(0)
        ..timeout(0);
      var steps = 0;
      while (c.winners == null && steps++ < 90) {
        c.act('cpu', c.bot('cpu', 1)!, 1);
      }
      expect(c.winners, ['cpu']);
      expect(steps, greaterThan(10), reason: 'a person must have a chance');
    }
  });

  test('best score wins when time is up, equal scores share, all equal is a tie', () {
    final g = running('2048')
      ..act('a', {'score': 64}, 1)
      ..act('b', {'score': 128}, 1)
      ..act('c', {'score': 128}, 1)
      ..timeout(1);
    expect(g.winners, ['b', 'c']);
    expect((running('2048')..timeout(1)).winners, isEmpty);
  });

  test('a race is won at the finish', () {
    final g = running('hexgl')..act('a', {'score': 900}, 1);
    g.act('b', {'score': Arcade.lap, 'over': true}, 1);
    expect(g.winners, ['b']);
  });

  test('scores never fall and nonsense is refused', () {
    final g = running('tower')
      ..act('a', {'score': 75}, 1)
      ..act('a', {'score': 25}, 1);
    expect(g.scores['a'], 75);
    for (final bad in [-1, 'many', null, Arcade.most + 1, 1.5]) {
      expect(g.act('a', {'score': bad}, 1), isNotNull, reason: '$bad');
    }
    expect(running('hexgl').act('a', {'score': Arcade.lap + 1}, 1), isNotNull);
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
      ..remove('b', 5);
    expect(g.winners, ['a']);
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
