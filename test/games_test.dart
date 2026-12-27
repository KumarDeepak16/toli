import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/games/bingo.dart';
import 'package:toli/games/doodle.dart';
import 'package:toli/games/game.dart';
import 'package:toli/games/guess.dart';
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
