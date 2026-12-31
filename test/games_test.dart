import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/games/bingo.dart';
import 'package:toli/games/doodle.dart';
import 'package:toli/games/game.dart';
import 'package:toli/games/ludo.dart';
import 'package:toli/games/rps.dart';
import 'package:toli/games/sketches.dart';
import 'package:toli/games/tictactoe.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/theme.dart';

void main() {
  test('match options are validated', () {
    expect(Match.validate('chess', 3, {}, 2), isNotNull);
    expect(Match.validate('ttt', 2, {}, 2), isNotNull);
    expect(Match.validate('ttt', 3, {}, 3), isNotNull);
    expect(Match.validate('ttt', 3, {}, 1), isNotNull);
    expect(Match.validate('doodle', 3, {'secs': 9999}, 2), isNotNull);
    expect(Match.validate('doodle', 3, {'secs': 60}, 2), isNull);
  });

  test('tic tac toe: turns, taken squares, win line, unbeatable hard CPU', () {
    final t = TicTacToe(['a', 'b'], Random(1))..start(0);
    expect(t.act('b', {'i': 0}, 0), isNotNull);
    expect(t.act('a', {'i': 9}, 0), isNotNull);
    expect(t.act('a', {'i': '0'}, 0), isNotNull);
    expect(t.act('a', {'i': 0}, 0), isNull);
    expect(t.act('b', {'i': 0}, 0), isNotNull);
    for (final (p, i) in [('b', 3), ('a', 1), ('b', 4), ('a', 2)]) {
      expect(t.act(p, {'i': i}, 0), isNull);
    }
    expect(t.winners, ['a']);
    for (var s = 0; s < 60; s++) {
      final g = TicTacToe(['me', 'cpu'], Random(s))..start(0);
      while (g.winners == null) {
        final p = g.seats[g.turn];
        g.act(p, g.bot(p, p == 'cpu' ? 2 : 0)!, 0);
      }
      expect(g.winners, isNot(['me']));
    }
  });

  group('ludo', () {
    /// A game where the next throws are known.
    Ludo rigged(List<int> dice, {List<String> seats = const ['a', 'b'], int pieces = 4}) => Ludo([...seats], _Dice(dice), pieces: pieces)..start(0);
    void roll(Ludo l) {
      expect(l.act(l.seats[l.turn], {'roll': true}, 0), isNull);
      l.timeout(0);
    }

    test('a six brings a piece out and rolls again, anything else passes', () {
      final l = rigged([3, 6, 2]);
      expect(l.act('b', {'roll': true}, 0), isNotNull, reason: 'not their turn');
      expect(l.act('a', {'i': 0}, 0), isNotNull, reason: 'roll first');
      roll(l);
      expect(
        [l.turn, l.at['a']],
        [
          1,
          [-1, -1, -1, -1],
        ],
      );
      roll(l);
      expect(
        [l.step, l.at['b']],
        [
          'busy',
          [0, -1, -1, -1],
        ],
        reason: 'all the same, so it goes by itself',
      );
      expect(l.act('b', {'roll': true}, 0), isNull);
      expect(l.rolls, 2, reason: 'a second tap does nothing');
      l.timeout(0);
      expect((l.step, l.turn), ('roll', 1));
      roll(l);
      l.timeout(0);
      expect((l.turn, l.at['b']!.first), (0, 2));
    });

    test('three sixes in a row lose the turn', () {
      final l = rigged([6, 6, 6]);
      l.at['a'] = [5, 5, 5, 5];
      for (var i = 0; i < 2; i++) {
        roll(l);
        if (l.step == 'move') l.act('a', {'i': 0}, 0);
        l.timeout(0);
      }
      final before = [...l.at['a']!];
      roll(l);
      expect([l.turn, l.at['a']], [1, before]);
    });

    test('landing on a rival sends them back and rolls again, stars are safe', () {
      // Corner 2 starts 26 squares on: its step 14 is square 40, step 21 is the star at 47.
      final l = rigged([2, 2]);
      l.at['a'] = [38, -1, -1, -1];
      l.at['b'] = [14, 14, 21, -1];
      roll(l);
      expect(
        [l.at['a']!.first, l.at['b']],
        [
          40,
          [-1, -1, 21, -1],
        ],
      );
      expect((l.last!['cut'] as List).length, 2);
      l.timeout(0);
      expect((l.turn, l.step), (0, 'roll'));
      l.at['a'] = [45, -1, -1, -1];
      roll(l);
      expect((l.at['a']!.first, l.at['b']![2]), (47, 21));
      l.timeout(0);
      expect(l.turn, 1);
    });

    test('home needs the exact number, and everyone home wins', () {
      final l = rigged([3, 1, 2]);
      l.at['a'] = [54, 56, 56, 56];
      l.at['b'] = [-1, -1, -1, -1];
      roll(l);
      expect((l.turn, l.at['a']!.first), (1, 54));
      roll(l);
      roll(l);
      expect(l.winners, isNull, reason: 'the piece is still walking');
      l.timeout(0);
      expect(l.winners, ['a']);
    });

    test('a pick is needed only when pieces differ, and is checked', () {
      final l = rigged([4]);
      l.at['a'] = [5, 20, 54, -1];
      roll(l);
      expect(
        [l.step, l.view('a')['can']],
        [
          'move',
          [0, 1],
        ],
      );
      for (final bad in [2, 3, 4, -1, '0', null]) {
        expect(l.act('a', {'i': bad}, 0), isNotNull);
      }
      expect(l.act('a', {'i': 1}, 0), isNull);
      expect(l.at['a'], [5, 24, 54, -1]);
    });

    test('the last piece walks by itself, up to the end', () {
      final l = rigged([2, 5, 3]);
      l.at['a'] = [56, 40, 56, 56];
      roll(l);
      expect([l.step, l.at['a']![1]], ['busy', 42]);
      l.timeout(0);
      roll(l); // b has nothing to move
      l.at['a'] = [56, 53, 55, 56];
      roll(l);
      expect(
        [l.step, l.at['a']],
        [
          'busy',
          [56, 56, 55, 56],
        ],
        reason: 'one piece is too close for a 3, so there is no choice',
      );
    });

    test('someone leaving never stalls the table, whatever is moving', () {
      for (var seed = 0; seed < 40; seed++) {
        for (final gone in ['a', 'b', 'c']) {
          final r = Random(seed), l = Ludo(['a', 'b', 'c'], r)..start(0);
          for (var i = 0; i < seed * 3; i++) {
            l.timeout(0);
          }
          if (l.winners != null) continue;
          l.remove(gone, 0);
          expect(l.view('a').toString(), isNot(contains('$gone:')));
          for (var i = 0; i < 9000 && l.winners == null; i++) {
            l.timeout(0);
          }
          expect(l.winners, hasLength(1));
        }
      }
    });

    test('whole matches finish, and the hard CPU beats the easy one', () {
      var hard = 0;
      for (var seed = 0; seed < 60; seed++) {
        final l = Ludo(seed.isEven ? ['hard', 'easy'] : ['easy', 'hard'], Random(seed), pieces: seed % 3 == 0 ? 2 : 4)..start(0);
        while (l.winners == null) {
          final p = l.seats[l.turn], b = l.bot(p, p == 'hard' ? 2 : 0);
          b == null ? l.timeout(0) : expect(l.act(p, b, 0), isNull);
        }
        if (l.winners!.single == 'hard') hard++;
      }
      expect(hard, greaterThan(33));
    });
  });

  test('bingo: cards, calls and marks', () {
    final b = Bingo(['a', 'b'], Random(2), fast: false)..start(0);
    expect({...b.boards['a']!}, {for (var i = 1; i <= 25; i++) i});
    expect(b.view('a').toString(), isNot(contains('${b.boards['b']}')));
    final [x, y, ...] = b.boards['a']!;
    expect(b.act('a', {'a': 0, 'b': 1}, 0), isNull);
    expect(b.boards['a']!.take(2), [y, x]);
    expect(b.view('a')['lines'], isA<int>(), reason: 'never tells how others are doing');
    b.act('a', {'ready': true}, 0);
    expect(b.act('a', {'shuffle': true}, 0), isNotNull);
    b.act('b', {'ready': true}, 0);
    expect(b.act('b', {'n': 5}, 0), isNotNull);
    expect(b.act('a', {'n': 26}, 0), isNotNull);
    expect(b.act('a', {'n': 5}, 0), isNull);
    expect(b.act('b', {'n': 5}, 0), isNotNull);
    expect(b.view('a')['cards'], isNull, reason: 'nobody peeks before the end');
    for (var i = 0; i < 40 && b.winners == null; i++) {
      b.timeout(0);
    }
    expect((b.view('a')['cards'] as Map)['b']['board'], b.boards['b']);
    final f = Bingo(['a', 'b'], Random(2), fast: true)..start(0);
    f.act('a', {'ready': true}, 0);
    f.act('b', {'ready': true}, 0);
    expect(f.act('a', {'n': 5}, 0), isNotNull, reason: 'not called yet');
  });

  test('stone paper scissors: hidden hands, knock-outs', () {
    final g = Rps(['a', 'b', 'c'], Random(1))..start(0);
    g.act('a', {'h': 0}, 0);
    expect(g.view('b')['hands'], isEmpty);
    expect(g.act('a', {'h': 1}, 0), isNotNull);
    g.act('b', {'h': 0}, 0);
    g.act('c', {'h': 2}, 0);
    expect(g.view('b')['hands'], {'a': 0, 'b': 0, 'c': 2});
    g.timeout(3000);
    expect(g.alive, ['a', 'b']);
    expect(g.act('c', {'h': 0}, 3000), isNotNull);
    for (final (x, y, w) in [(1, 0, 'a'), (2, 1, 'a'), (0, 2, 'a'), (0, 1, 'b')]) {
      final d = Rps(['a', 'b'], Random(1))..start(0);
      d.act('a', {'h': x}, 0);
      d.act('b', {'h': y}, 0);
      d.timeout(1);
      expect(d.winners, [w]);
    }
  });

  test('bingo has a new colour every round, the same on every phone', () {
    final seen = [for (var r = 1; r <= 6; r++) C.round('bingo', 'abc123', r)];
    expect(seen.toSet().length, 6);
    expect(C.round('bingo', 'abc123', 1), seen.first);
    expect(C.round('ttt', 'abc123', 1), C.round('ttt', 'zzz', 5));
  });
  test('names are always one word', () {
    for (final (a, b) in [
      ('golu glitch', 'goluGlitch'),
      ('  Deepak   kumar ', 'DeepakKumar'),
      ('Asha', 'Asha'),
      ('a b c', 'aBC'),
      ('   ', null),
      ('x' * 15, null),
    ]) {
      expect(cleanName(a), b);
    }
  });
  test('the next round starts as soon as every person has tapped', () {
    Match ended(Map<String, int> bots) {
      final m = Match(id: 'x', kind: 'rps', bestOf: 5, opts: {}, seats: ['a', 'b', 'c'], bots: bots, rng: Random(2))..begin(0);
      m.wake(m.wakeAt!);
      (m.game as Rps).winners = ['a'];
      m.act('a', {'n': -1}, 5000);
      m.wake(5000);
      expect(m.phase, Phase.roundEnd);
      return m;
    }

    final cpu = ended({'b': 1, 'c': 1});
    expect(cpu.act('a', {'next': true}, 5100), isNull);
    expect((cpu.phase, cpu.round), (Phase.intro, 2), reason: 'CPUs never keep you waiting');
    expect(cpu.act('a', {'next': true}, 5150), isNull, reason: 'a second tap is harmless');
    expect(cpu.round, 2);

    final people = ended({'c': 1});
    people.act('a', {'next': true}, 5100);
    expect(people.phase, Phase.roundEnd);
    expect(people.view('b', 5100)['ready'], ['a']);
    expect(people.act('stranger', {'next': true}, 5100), isNotNull);
    people.act('b', {'next': true}, 5200);
    expect(people.phase, Phase.intro);

    final gone = ended({'c': 1})..act('a', {'next': true}, 5100);
    gone.remove('b', 5200);
    expect(gone.phase, Phase.intro, reason: 'nobody waits for someone who left');
  });
  test('doodle: against a CPU one vote settles it', () {
    for (final pick in ['me', 'cpu']) {
      final d = Doodle(['me', 'cpu'], Random(1), secs: 30, humans: 1)..start(0);
      d.act('me', {'word': 'Cat'}, 1);
      for (final p in ['me', 'cpu']) {
        d.act(p, {
          's': [0, 10, 1, 1, 50, 50],
        }, 2);
        d.act(p, {'done': true}, 2);
      }
      d.timeout(3);
      if (d.step != 'vote') d.timeout(4);
      expect(d.step, 'vote');
      final places = [...d.shown];
      d.act('cpu', d.bot('cpu', 1)!, 5);
      expect(d.winners, isNull);
      d.act('me', {'vote': pick}, 6);
      expect(d.winners, [pick]);
      expect(d.view('me')['shown'], places, reason: 'cards stay where they were');
    }
  });
  test('doodle: word, strokes, voting, and a tie is shared', () {
    final d = Doodle(['a', 'b'], Random(1), secs: 30, humans: 2)..start(0);
    expect(d.view('b').containsKey('ideas'), isFalse);
    expect(d.act('b', {'word': 'x'}, 0), isNotNull);
    expect(d.act('a', {'word': '   '}, 0), isNotNull);
    expect(d.act('a', {'word': 'x' * 31}, 0), isNotNull);
    expect(d.act('a', {'word': ' big   cat '}, 0), isNull);
    expect(d.word, 'big cat');
    for (final bad in [
      null,
      [1, 2],
      [99, 10, 1, 1],
      [1, 10, 1, 1, 1],
      [1, 10, 'x', 1],
      List.filled(9000, 1),
    ]) {
      expect(d.act('a', {'s': bad}, 0), isNotNull);
    }
    expect(
      d.act('a', {
        's': [1, 10, -50, 9000],
      }, 0),
      isNull,
    );
    expect(d.art['a']!.single, [1, 10, 0, 2400]);
    d.act('b', {
      's': [1, 10, 5, 5],
    }, 0);
    expect(d.gallery, isEmpty);
    d.timeout(1);
    d.timeout(2);
    expect(d.step, 'vote');
    d.act('a', {'vote': 'a'}, 3);
    d.act('b', {'vote': 'b'}, 3);
    expect(d.winners, unorderedEquals(['a', 'b']), reason: 'a tie is shared');
    final t = Doodle(['a', 'b', 'c'], Random(1), secs: 30, humans: 3)..start(0);
    t.act('a', {'word': 'cat'}, 0);
    for (final p in t.seats) {
      t.act(p, {
        's': [1, 10, 5, 5],
      }, 0);
    }
    t.timeout(1);
    t.timeout(2);
    expect(t.act('a', {'vote': 'a'}, 3), isNotNull);
  });

  test('every CPU sketch is made of valid strokes', () {
    for (final w in [...sketches.keys, 'anything else']) {
      for (final s in sketchOf(w, Random(1), 0)) {
        expect(Doodle.parseStroke(s), isNotNull, reason: w);
      }
    }
  });
}

/// Throws the given numbers, in order.
class _Dice implements Random {
  _Dice(this.next);
  final List<int> next;
  @override
  int nextInt(int max) => next.removeAt(0) - 1;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
