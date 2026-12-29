import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/games/doodle.dart';
import 'package:toli/games/game.dart';
import 'package:toli/games/sketches.dart';
import 'package:toli/ui/theme.dart';
import 'package:toli/games/snakes.dart';
import 'package:toli/games/sort.dart';

void main() {
  test('snakes: every board is different, fair and never a dead end', () {
    final boards = <String>{};
    var crossed = 0;
    for (var seed = 0; seed < 300; seed++) {
      final (snakes, ladders) = Snakes.lay(Random(seed));
      boards.add('$snakes$ladders');
      expect(snakes.length, greaterThanOrEqualTo(7));
      expect(Snakes.spot(99).$2 - Snakes.spot(snakes[99]!).$2, greaterThan(3), reason: 'a long one right before the end');
      expect(ladders.length, greaterThanOrEqualTo(7));
      final ends = [...snakes.keys, ...snakes.values, ...ladders.keys, ...ladders.values];
      expect(ends.toSet(), hasLength(ends.length), reason: 'nothing leads into something else');
      expect(ends, everyElement(inInclusiveRange(2, 99)));
      snakes.forEach((h, t) => expect(Snakes.spot(h).$2, greaterThan(Snakes.spot(t).$2)));
      ladders.forEach((f, t) => expect(Snakes.spot(f).$2, lessThan(Snakes.spot(t).$2)));
      for (var n = 2; n <= 94; n++) {
        expect([for (var k = 0; k < 6; k++) snakes.containsKey(n + k)].every((x) => x), isFalse);
      }
      crossed += snakes.length;
    }
    expect(boards, hasLength(300));
    expect(crossed, greaterThan(0));
  });

  test('snakes: bites, climbs, the exact end, three sixes, and how long it takes', () {
    var turns = 0, bites = 0, climbs = 0, outs = 0;
    for (var seed = 0; seed < 200; seed++) {
      final g = Snakes(['a', 'b', 'c'], Random(seed))..start(0);
      expect(g.act('b', {'roll': true}, 0), isNotNull);
      while (g.winners == null) {
        final p = g.seats[g.turn], from = g.at[p]!, was = g.moves;
        if (g.step == 'roll') {
          expect(g.act(p, {'roll': true}, 0), isNull);
          expect(g.act(p, {'roll': true}, 0), isNull, reason: 'a second tap does nothing');
          turns++;
        } else {
          g.timeout(0);
        }
        if (g.stuck == 'out') {
          outs++;
          expect((from, g.at[p]), (0, 0));
          expect(g.die, isNot(anyOf(1, 6)));
        }
        if (g.moves == was) continue;
        if (from == 0) expect(g.die, anyOf(1, 6));
        final to = from == 0 ? 1 : from + g.die!, end = g.at[p]!;
        expect(end, g.snakes[to] ?? g.ladders[to] ?? to);
        if (end < to) bites++;
        if (end > to) climbs++;
      }
      expect(g.at[g.winners!.single], 100);
    }
    expect(bites, greaterThan(200));
    expect(climbs, greaterThan(200));
    expect(outs, greaterThan(200));
    // Three players, about two and a half seconds a turn.
    expect(turns / 200, inInclusiveRange(35, 150));
  });

  test('snakes: someone leaves on their turn', () {
    final g = Snakes(['a', 'b', 'c'], Random(1))..start(0);
    g
      ..act('a', {'roll': true}, 0)
      ..remove('a', 10);
    expect((g.seats[g.turn], g.step), ('b', 'roll'));
    expect(g.act('b', {'roll': true}, 20), isNull);
  });

  test('sharbat: tables can be solved, are quick to make, and pours follow the rules', () {
    final sw = Stopwatch()..start();
    for (final level in [0, 1, 2]) {
      for (var seed = 0; seed < 12; seed++) {
        final g = Sort(['a'], Random(seed), level: level);
        for (final (i, t) in g.tables.indexed) {
          expect(t, hasLength(Sort.colours[level][i] + Sort.spare));
          final h = Sort.copy(t);
          for (final (a, b) in Sort.solve(t)!) {
            final n = Sort.pours(h, a, b);
            expect(n, greaterThan(0));
            Sort.pour(h, a, b, n);
          }
          expect(Sort.sorted(h), isTrue);
        }
      }
    }
    expect(sw.elapsedMilliseconds / 36, lessThan(120), reason: 'made while everybody waits');
    final g = <List<int>>[
      [0, 1, 1],
      [2, 1],
      [],
      [3, 3, 3, 3],
    ];
    expect(
      [Sort.pours(g, 0, 1), Sort.pours(g, 1, 0), Sort.pours(g, 0, 2), Sort.pours(g, 0, 3), Sort.pours(g, 0, 0), Sort.pours(g, 2, 0), Sort.pours(g, 0, 9)],
      [2, 1, 2, 0, 0, 0, 0],
    );
  });

  /// Plays a whole table for [p].
  void table(Sort g, String p, int at) {
    for (final (a, b) in Sort.solve([for (final x in g.view(p)['glasses'] as List) (x as List).cast<int>().toList()])!) {
      expect(g.act(p, {'a': a, 'b': b}, at), isNull);
    }
  }

  test('sharbat: everyone finishes or gives up before it ends, more tables win, then less time', () {
    final g = Sort(['a', 'b', 'c'], Random(3))..start(0);
    expect('${g.view('a')['glasses']}', '${g.view('b')['glasses']}', reason: 'the same table for all');
    for (final (i, at) in [10000, 20000, 60000].indexed) {
      table(g, 'a', at);
      table(g, 'b', at - 1000 - i);
    }
    expect(g.winners, isNull, reason: 'c is still sorting');
    expect(g.act('a', {'a': 0, 'b': 1}, 61000), isNull, reason: 'a late tap is no mistake');
    table(g, 'c', 5000);
    g.act('c', {'give': true}, 70000);
    expect(g.winners, ['b']);
    expect((g.view('x')['places'] as Map)['c'], containsPair('done', 1));

    final none = Sort(['a', 'b'], Random(3))..start(0);
    none
      ..act('a', {'give': true}, 1)
      ..timeout(Sort.capMs);
    expect(none.winners, isEmpty);
    final gone = Sort(['a', 'b'], Random(3))..start(0);
    gone
      ..act('a', {'give': true}, 1)
      ..remove('b', 2);
    expect(gone.winners, isEmpty);
  });

  test('sharbat: a phone that shows something wrong is put right, and undo counts too', () {
    final g = Sort(['a', 'b'], Random(3))..start(0);
    final start = '${g.view('a')['glasses']}';
    final (a, b) = Sort.solve(g.tables.first)!.first;
    g.act('a', {'a': a, 'b': b}, 1);
    expect((g.news, g.view('a')['n']), (false, 1), reason: 'an ordinary pour is nobody else\'s business');
    g.act('a', {'undo': true}, 2);
    expect((g.news, g.view('a')['n'], '${g.view('a')['glasses']}'), (true, 2, start));
    for (final bad in [
      {'a': 0, 'b': 0},
      {'a': -1, 'b': 99},
      {'a': 'x'},
      <String, dynamic>{},
    ]) {
      expect(g.act('a', bad, 3), isNull);
      expect(g.news, isTrue);
      expect('${g.view('a')['glasses']}', start);
    }
  });

  test('sharbat alone: it never ends, brings more colours, and another table when asked', () {
    final m = Match(id: 'x', kind: 'sort', bestOf: 1, opts: const {'up': 6}, seats: ['a'], bots: const {}, rng: Random(2))..begin(0);
    m.wake(m.wakeAt!);
    final g = m.game as Sort;
    expect(m.wakeAt, isNull, reason: 'no clock');
    for (var i = 0; i < 6; i++) {
      final v = g.view('a');
      expect(v['up'], 6 + i);
      final n = (v['glasses'] as List).length - Sort.spare;
      expect(n, i < 2 ? 9 + i : inInclusiveRange(6, 11));
      if (i == 0) {
        g.act('a', {'new': true}, 1);
        expect((g.view('a')['glasses'] as List), hasLength(n + Sort.spare));
        expect('${g.view('a')['glasses']}', isNot('${v['glasses']}'));
      }
      table(g, 'a', 100 + i);
      expect(g.winners, isNull);
    }
    expect(Sort(['a'], Random(1), up: 0).tables.single, hasLength(3 + Sort.spare));
  });

  test('sharbat: every CPU gets there, stronger ones sooner', () {
    double run(int level) {
      var steps = 0;
      for (var seed = 0; seed < 10; seed++) {
        final g = Sort(['x'], Random(seed))..start(0);
        while (g.winners == null) {
          expect(g.act('x', g.bot('x', level)!, steps++), isNull);
        }
        expect(((g.view('x')['places'] as Map)['x'] as Map)['done'], 3);
      }
      return steps / 10;
    }

    final all = [run(0), run(1), run(2)];
    expect(all[0], greaterThan(all[1]));
    expect(all[1], greaterThan(all[2]));
  });

  test('doodle: every word can be used, and with a CPU only what it can draw is offered', () {
    expect(words.toSet(), hasLength(words.length));
    for (final w in words) {
      expect(w.split(' ').length, lessThan(3), reason: w);
      final g = Doodle(['a', 'b'], Random(1), secs: 30, humans: 2)..start(0);
      expect(g.act('a', {'word': w}, 0), isNull, reason: w);
    }
    expect(Doodle(['a', 'b'], Random(1), secs: 30, humans: 2).ideas, unorderedEquals(words));
    final cpu = Doodle(['a', 'b'], Random(1), secs: 30, humans: 1).ideas;
    expect(cpu.length, greaterThan(50));
    expect(cpu.where((w) => sketchFor(w) == null), isEmpty);
    expect((sketchFor('Flower pot'), sketchFor('hot chai'), sketchFor('Scatter')), ('Flower', 'Cutting chai', null));
    expect(C.pens, hasLength(Doodle.eraser), reason: 'a colour for every pen');
  });

  test('doodle: a tie is shared at once, and the new strokes are checked', () {
    final g = Doodle(['a', 'b'], Random(1), secs: 30, humans: 2)..start(0);
    g
      ..act('a', {'word': 'Mango'}, 0)
      ..act('a', {
        's': [9, 216, 0, 0, 10, 10],
      }, 1)
      ..act('b', {
        's': [Doodle.eraser, Doodle.area, 0, 0, 10, 10, 20, 0],
      }, 1)
      ..timeout(2)
      ..timeout(3);
    expect(g.art['b'], hasLength(1));
    g
      ..act('a', {'vote': 'a'}, 4)
      ..act('b', {'vote': 'b'}, 5);
    expect(g.winners, unorderedEquals(['a', 'b']), reason: 'nobody votes twice');
    for (final bad in [
      [25, 16, 0, 0, 1, 1],
      [0, 121, 0, 0, 1, 1],
      [0, 200, 0, 0, 1, 1],
      [0, 321, 0, 0, 1, 1],
      [0, 401, 0, 0, 1, 1],
      [0, 500, 0, 0, 1, 1],
    ]) {
      expect(Doodle.parseStroke(bad), isNull, reason: '$bad');
    }
  });
}
