import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/games/bingo.dart';
import 'package:toli/games/doodle.dart';
import 'package:toli/games/game.dart';
import 'package:toli/games/guess.dart';
import 'package:toli/games/ludo.dart';
import 'package:toli/games/rps.dart';
import 'package:toli/games/sketches.dart';
import 'package:toli/games/tictactoe.dart';
import 'package:toli/games/ulta.dart';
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

  group('rewind', () {
    Json tape(String by) => {'tape': 'tape-${by * 32}'};

    /// Everyone sent a tape: a guesses b, b guesses c, and so on around.
    Ulta sent(List<String> seats) {
      final u = Ulta([...seats], Random(1), secs: 60)..start(0);
      for (final s in seats) {
        expect(u.act(s, tape(s), 0), isNull);
      }
      return u;
    }

    test('all send at once, each gets only the reverse of the next', () {
      final u = Ulta(['a', 'b', 'c'], Random(1), secs: 60)..start(0);
      for (final bad in [
        <String, dynamic>{},
        {'tape': '../etc'},
        {'guess': 'early'},
        {'ok': true},
      ]) {
        expect(u.act('a', bad, 0), isNotNull, reason: '$bad');
      }
      expect(u.act('a', tape('a'), 0), isNull);
      expect(u.act('a', tape('a'), 0), isNotNull, reason: 'one song each');
      expect((u.step, '${u.view('b')['sent']}', u.view('b')['of'], u.view('b')['tape']), ('sing', '[a]', null, null));
      u.act('b', tape('b'), 0);
      u.act('c', tape('c'), 1000);
      expect((u.step, u.deadline), ('guess', 61000));
      expect([for (final s in 'abc'.split('')) u.view(s)['tape']], ['tape-${'b' * 32}', 'tape-${'c' * 32}', 'tape-${'a' * 32}']);
    });

    test('two chances, and only the singer says right or wrong', () {
      final u = sent(['a', 'b']);
      expect(u.act('b', {'ok': true}, 0), isNotNull, reason: 'nothing was said yet');
      expect(u.act('a', {'guess': '  '}, 0), isNotNull);
      expect(u.act('a', {'guess': ' Tum  hi ho '}, 0), isNull);
      expect('${u.view('b')['last']}', '{a: [Tum hi ho, null]}');
      expect(u.act('a', {'guess': 'Another'}, 0), 'Wait for the answer');
      expect(u.act('a', {'ok': true}, 0), isNotNull, reason: 'nobody answers for themselves');
      expect(u.act('b', {'ok': false}, 0), isNull);
      u.act('a', {'guess': 'Kesariya'}, 0);
      expect(u.act('b', {'ok': true}, 1000), isNull);
      // b still guesses, with a last call.
      expect((u.right.join(), u.winners, u.deadline), ('a', null, 1000 + Ulta.lastMs));
      u
        ..act('b', {'guess': 'One'}, 1000)
        ..act('a', {'ok': false}, 1000)
        ..act('b', {'guess': 'Two'}, 1000);
      expect(u.winners, isNull, reason: 'the second one is not answered yet');
      u.act('a', {'ok': false}, 1000);
      expect(u.winners, ['a']);
      final both = sent(['a', 'b'])
        ..act('a', {'guess': 'x'}, 0)
        ..act('b', {'guess': 'y'}, 0)
        ..act('a', {'ok': true}, 0)
        ..act('b', {'ok': true}, 0);
      expect(both.winners, ['b', 'a'], reason: 'both get their point');
    });

    test('an answer that never comes does not cost the point', () {
      final u = sent(['a', 'b'])
        ..act('a', {'guess': 'Kesariya'}, 0)
        ..timeout(60000);
      expect((u.winners, u.deadline), (null, 60000 + Ulta.judgeMs));
      expect(u.act('b', {'guess': 'late'}, 60001), 'Time is up');
      u.timeout(75000);
      expect(u.winners, ['a']);
      expect((sent(['a', 'b'])..timeout(0)).winners, isEmpty);
    });

    test('missing songs, giving up, people leave', () {
      Ulta open(List<String> seats) => Ulta([...seats], Random(1), secs: 60)..start(0);
      expect((open(['a', 'b'])..timeout(0)).winners, isEmpty);
      final one = open(['a', 'b'])
        ..act('a', tape('a'), 0)
        ..timeout(0);
      expect(one.winners, ['a'], reason: 'the only one who sang');
      final two = open(['a', 'b', 'c'])
        ..act('a', tape('a'), 0)
        ..act('c', tape('c'), 0)
        ..timeout(0);
      expect((two.step, two.view('a')['of'], two.view('b')['of']), ('guess', 'c', null));
      expect(two.act('b', {'guess': 'One'}, 0), isNotNull, reason: 'no song, no guess');
      expect(
        (sent(['a', 'b'])
              ..act('a', {'out': true}, 0)
              ..act('b', {'out': true}, 0))
            .winners,
        isEmpty,
      );
      // c is gone, so nobody can tell b right from wrong. a and its singer b go on.
      final left = sent(['a', 'b', 'c'])..remove('c', 0);
      expect(left.winners, isNull);
      left
        ..act('a', {'guess': 'x'}, 0)
        ..act('b', {'ok': true}, 0);
      expect(left.winners, ['a']);
      final gone = open(['a', 'b', 'c'])
        ..act('a', tape('a'), 0)
        ..act('b', tape('b'), 0)
        ..remove('c', 0);
      expect(gone.step, 'guess', reason: 'nobody waits for someone who left');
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
    final f = Bingo(['a', 'b'], Random(2), fast: true)..start(0);
    f.act('a', {'ready': true}, 0);
    f.act('b', {'ready': true}, 0);
    expect(f.act('a', {'n': 5}, 0), isNotNull, reason: 'not called yet');
  });

  test('guess: everyone hides a number and cracks the next player', () {
    final g = Guess(['a', 'b', 'c'], Random(3), max: 100)..start(0);
    expect(g.act('a', {'n': 0}, 0), isNotNull);
    expect(g.act('a', {'n': 10}, 0), isNull);
    expect(g.act('a', {'n': 11}, 0), isNotNull, reason: 'no changing your mind');
    g.act('b', {'n': 60}, 0);
    expect(g.view('a')['step'], 'hide');
    g.act('c', {'n': 30}, 0);
    expect(g.view('a')['step'], 'guess');
    expect(
      [
        for (final p in ['a', 'b', 'c']) (g.view(p)['mine'], g.view(p)['aim']),
      ],
      [(10, 'b'), (60, 'c'), (30, 'a')],
    );
    expect('${g.view('a')}'.contains('60'), isFalse, reason: 'secrets stay on the host');
    expect('${g.view('watcher')}'.contains('60'), isFalse);

    expect(g.act('b', {'n': 50}, 0), isNotNull, reason: 'not their turn');
    expect(g.act('a', {'n': 50}, 0), isNull);
    expect((g.view('a')['low'], g.view('a')['high']), (50, 101));
    expect((g.view('b')['low'], g.view('b')['high']), (0, 101), reason: 'each number has its own range');
    g.act('b', {'n': 31}, 0);
    g.act('c', {'n': 9}, 0);
    expect(g.act('a', {'n': 50}, 0), isNotNull, reason: 'ruled out');
    expect(g.act('a', {'n': 60}, 0), isNull);
    expect(g.winners, ['a']);
    expect(g.view('c')['secret'], 60);

    final slow = Guess(['a', 'b'], Random(3), max: 50)..start(0);
    slow.act('a', {'n': 7}, 0);
    slow.timeout(1);
    expect((slow.step, slow.secrets['a'], slow.secrets.length), ('guess', 7, 2), reason: 'idle people get a number');
    final left = Guess(['a', 'b', 'c'], Random(3), max: 50)..start(0);
    left.act('a', {'n': 7}, 0);
    left.act('b', {'n': 8}, 0);
    left.remove('c', 1);
    expect(left.step, 'guess', reason: 'nobody waits for someone who left');
    expect(left.target('b'), 'a');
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
      final m = Match(id: 'x', kind: 'guess', bestOf: 5, opts: {}, seats: ['a', 'b', 'c'], bots: bots, rng: Random(2))..begin(0);
      m.wake(m.wakeAt!);
      (m.game as Guess).winners = ['a'];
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
      expect(d.revote, isFalse);
      expect(d.winners, [pick]);
      expect(d.view('me')['shown'], places, reason: 'cards stay where they were');
    }
  });
  test('doodle: word, strokes, voting and one revote', () {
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
    expect(d.revote, isTrue);
    d.act('a', {'vote': 'b'}, 4);
    d.act('b', {'vote': 'b'}, 4);
    expect(d.winners, ['b']);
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
