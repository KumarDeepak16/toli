import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:toli/core/app.dart';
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
import 'package:toli/ui/game_screen.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/room_screen.dart';
import 'package:toli/ui/theme.dart';

import 'net_util.dart';
import 'stage.dart';

void main() {
  setUpAll(() async {
    await loadFonts();
    await openStore();
  });

  Future<void> show(
    WidgetTester t,
    String name,
    String kind,
    int people,
    bool Function(Match) stop, {
    int seed = 4,
    Json opts = const {},
    Iterable<String>? on,
    int bestOf = 3,
  }) async {
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(people).toList());
    currentRoom.value = h;
    final m = play(kind, [for (final p in h.players.value) p.id], stop, seed: seed, opts: opts, bestOf: bestOf);
    expect(stop(m), isTrue, reason: '$name never reached');
    h.put(m: m);
    // Two CPUs draw alike, so one of them gets it wrong here.
    if (name.endsWith('vote-2')) h.art['stage/1/${friends[0].id}'] = sketchOf('no idea', Random(3), 2);
    await shoot(
      t,
      name,
      () => const RoomScreen(),
      on: on,
      then: (t) async {
        final cell = find.byWidgetPredicate((w) => w is Tap && RegExp(r'^\d+(, marked)?$').hasMatch(w.label ?? ''));
        if (kind == 'bingo') expect(t.getSize(cell.first).shortestSide, greaterThan(36), reason: '$name numbers are too small to tap');
        final board = find.byType(Board);
        if (board.evaluate().isNotEmpty) expect(t.getSize(board).shortestSide, greaterThan(170), reason: '$name board is too small to tap');
      },
    );
  }

  bool playing(Match m) => m.phase == Phase.play;

  testWidgets('intro', (t) => show(t, '10-intro', 'ttt', 1, (m) => true));
  testWidgets('round flash: sweeps in, says who and which round, sweeps off', (t) async {
    for (final (name, people) in [('10-flash', 1), ('10-flash-8', 7)]) {
      final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(people).toList());
      currentRoom.value = h;
      final kind = people == 1 ? 'ttt' : 'bingo', ids = [for (final p in h.players.value) p.id];
      final before = play(kind, ids, (m) => m.phase == Phase.roundEnd);
      final m = play(kind, ids, (m) => m.round == 2);
      expect(m.lastWinners, before.game.winners);
      expect(m.phase, Phase.intro);
      h.put(m: before);
      // The stage pumps 800 ms more after this and then takes its picture, so the flash starts just before.
      await shoot(
        t,
        name,
        () => const RoomScreen(),
        then: (t) async {
          h.put(m: before);
          await t.pump();
          expect(find.text('Round 2'), findsNothing);
          h.put(m: m);
          await t.pump();
          expect(find.text('Round 2'), findsOneWidget);
        },
      );
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Round 2'), findsNothing);
      h.put(m: before);
    }
  });
  testWidgets('tic tac toe', (t) async {
    await show(t, '11-ttt', 'ttt', 1, (m) => playing(m) && (m.game as TicTacToe).board.where((x) => x >= 0).length == 4);
    await show(t, '11-ttt-end', 'ttt', 1, (m) => m.phase == Phase.roundEnd, on: ['phone', 'small']);
  });
  testWidgets('long names fit beside the clock', (t) async {
    for (final (i, name) in ['GoluGlitch', 'Abhimanyusingh'].indexed) {
      final h = StageHost(store.profile!, stageFiles())
        ..put(
          people: [
            Player('long', name, const [1, 1, 3, 3, 0], level: 1),
          ],
        )
        ..net.value = Net.live;
      currentRoom.value = h;
      h.put(m: play('ttt', [for (final p in h.players.value) p.id], playing));
      await shoot(t, '11-names-$i', () => const RoomScreen(), on: ['small', 'phone'], then: (t) async => expect(find.text(name), findsOneWidget));
    }
  });
  testWidgets('round over, and the menu', (t) async {
    await show(t, '10-round-end', 'ttt', 1, (m) => m.phase == Phase.roundEnd, on: ['phone', 'small']);
    final h = currentRoom.value!..net.value = Net.live;
    expect(h.match.value, isNotNull);
    await shoot(t, '10-menu', () => const RoomScreen(), on: ['phone'], then: (t) => t.tap(find.byIcon(SolarIconsBold.menuDots)));
    await shoot(t, '10-slam', () => const RoomScreen(), on: ['phone'], ms: 600);
    Sound.extra = [
      for (final f in Directory('assets/voice').listSync())
        if (f.uri.pathSegments.last case final n when n.startsWith('my-')) n.replaceAll('.mp3', ''),
    ];
    await shoot(t, '10-board', () => const RoomScreen(), on: ['phone', 'small'], then: (t) => t.tap(find.byIcon(SolarIconsBold.musicNote)));
    // Held sounds move to the top and stay there.
    await shoot(
      t,
      '10-board-picks',
      () => const RoomScreen(),
      on: ['phone'],
      then: (t) async {
        await t.tap(find.byIcon(SolarIconsBold.musicNote));
        for (var i = 0; i < 6; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Your picks'), findsNothing);
        await t.longPress(find.text('Jhukega nahi'));
        await t.pump();
        expect([find.text("Your picks").evaluate().length, find.text("Jhukega nahi").evaluate().length], [1, 1]);
        expect(store.pins, ['my-win-Jhukega_nahi']);
      },
    );
    store.pin('my-win-Jhukega_nahi');
    expect(store.pins, isEmpty);
    Sound.extra = const [];
  });
  testWidgets('bingo', (t) async {
    await show(t, '12-bingo-setup', 'bingo', 2, (m) => playing(m) && (m.game as Bingo).setup);
    await show(t, '12-bingo', 'bingo', 3, (m) => playing(m) && (m.game as Bingo).called.length == 13);
    await show(t, '12-bingo-8', 'bingo', 7, (m) => playing(m) && (m.game as Bingo).called.length == 9, on: ['small', 'phone']);
  });
  testWidgets('ludo', (t) async {
    Ludo l(Match m) => m.game as Ludo;
    int out(Match m) => l(m).at.values.expand((x) => x).where((x) => x >= 0).length;
    await show(t, '17-ludo-start', 'ludo', 1, (m) => playing(m));
    await show(t, '17-ludo', 'ludo', 3, (m) => playing(m) && l(m).step == 'move' && m.seats.indexOf(l(m).seats[l(m).turn]) == 0 && out(m) > 7, bestOf: 1);
    await show(t, '17-ludo-end', 'ludo', 2, (m) => m.phase == Phase.roundEnd, on: ['phone', 'small']);
  });
  testWidgets('ludo plays on screen: throws, walks and hits draw without a hitch', (t) async {
    await t.runAsync(loadArt);
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(1).toList());
    currentRoom.value = h;
    final ids = [for (final p in h.players.value) p.id];
    final m = Match(id: 'live', kind: 'ludo', bestOf: 1, opts: {}, seats: ids, bots: {for (final s in ids) s: 2}, rng: Random(4))..begin(0);
    m.wake(m.wakeAt!);
    h.put(m: m);
    await t.pumpWidget(
      MaterialApp(
        theme: theme(),
        home: const Toaster(child: RoomScreen()),
      ),
    );
    // Only your own pieces can be picked, and two on one square count as one token.
    final mine = Ludo(ids, Random(1))
      ..step = 'move'
      ..die = 2
      ..at[ids[0]] = [3, 3, 9, -1]
      ..at[ids[1]] = [3, 9, -1, -1];
    final sem = t.ensureSemantics();
    final live = m.game;
    m.game = mine;
    h.put(m: m);
    await t.pump();
    await t.pump();
    expect(find.semantics.byLabel(RegExp('^Move piece')), findsNWidgets(2));
    sem.dispose();
    m.game = live;
    h.put(m: m);

    var hits = 0;
    for (var i = 0; i < 900 && hits < 2; i++) {
      final at = m.wakeAt!, moves = (m.game as Ludo).moves;
      m.wake(at);
      h.put(m: m);
      if ((m.game as Ludo).moves != moves && ((m.game as Ludo).last!['cut'] as List).isNotEmpty) hits++;
      for (var f = 0; f < 5; f++) {
        await t.pump(const Duration(milliseconds: 230));
      }
      expect(t.takeException(), isNull);
    }
    expect(hits, 2);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
  testWidgets('ulta gaana: sing, listen, guess, reveal', (t) async {
    // Stands in for the phone's microphone.
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('toli/device'), (c) async {
      if (c.method == 'record') File((c.arguments as Map)['path'] as String).writeAsBytesSync(tone(64000));
      return switch (c.method) {
        'record' => 'on',
        'recorded' => true,
        'level' => .4,
        _ => null,
      };
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('toli/device'), null));
    Future<void> beat() => t.pump(const Duration(milliseconds: 300));
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(2).toList());
    currentRoom.value = h;
    final ids = [for (final p in h.players.value) p.id];
    Match game(List<String> seats, {Map<String, int> bots = const {}}) {
      final m = Match(id: 'u', kind: 'ulta', bestOf: 1, opts: {}, seats: seats, bots: bots, rng: Random(2))..begin(0);
      m.wake(m.wakeAt!);
      return m;
    }

    // The singer.
    h.put(m: game(ids));
    await shoot(t, '18-ulta-sing', () => const RoomScreen());
    await shoot(
      t,
      '18-ulta-sung',
      () => const RoomScreen(),
      on: ['phone', 'small'],
      then: (t) async {
        await t.tap(find.bySemanticsLabel('Record'));
        await beat();
        await t.tap(find.bySemanticsLabel('Stop'));
        await beat();
        expect(find.bySemanticsLabel('Stop playing'), findsOneWidget, reason: 'it plays in reverse by itself');
        expect(find.text('Send'), findsOneWidget);
        expect(find.text('Name it and send'), findsOneWidget);
      },
    );
    // The other side: a singer at work, then someone who listens.
    final song = {'song': 'Tum hi ho', 'tape': 'tape-${'c' * 32}'}, copy = {'copy': 'tape-${'d' * 32}'};
    h.put(m: game([ids[1], ids[0]]));
    await shoot(t, '18-ulta-they-sing', () => const RoomScreen(), on: ['phone'], then: (t) async => expect(find.text('Asha is singing'), findsOneWidget));
    h.put(m: game([ids[0], ids[1]])..act(ids[0], song, 1));
    await shoot(
      t,
      '18-ulta-they-listen',
      () => const RoomScreen(),
      on: ['phone'],
      then: (t) async {
        expect(find.text('Asha is listening'), findsOneWidget);
        await t.tap(find.bySemanticsLabel('Voice, sounds and chat'));
      },
    );
    // Against a CPU: record, send, and its try comes back to be heard.
    final mine = game([ids[0], ids[1]], bots: {ids[1]: 1});
    h.put(m: mine);
    await shoot(
      t,
      '18-ulta-answer',
      () => const RoomScreen(),
      on: ['phone'],
      then: (t) async {
        await t.tap(find.bySemanticsLabel('Record'));
        await beat();
        await t.tap(find.bySemanticsLabel('Stop'));
        await beat();
        mine.act(ids[0], song, 1);
        h.put(m: mine);
        await beat();
        expect(find.text('Asha is listening'), findsOneWidget);
        mine.wake(mine.wakeAt!);
        h.put(m: mine);
        await beat();
        await beat();
        expect(find.text('Asha is guessing'), findsOneWidget);
        expect(find.bySemanticsLabel('Stop: Try of Asha'), findsOneWidget, reason: 'it plays by itself');
      },
    );
    // Someone else sings, this phone listens, sings it back and guesses.
    final cpu = game([ids[1], ids[0]], bots: {ids[1]: 1});
    cpu.wake(cpu.wakeAt!);
    expect((cpu.game as Ulta).step, 'guess');
    h.put(m: cpu);
    await shoot(
      t,
      '18-ulta-guess',
      () => const RoomScreen(),
      then: (t) async {
        // The tape comes first, then your own try, then the guess.
        expect(find.text('Listen to Asha'), findsOneWidget);
        expect(find.bySemanticsLabel('Record'), findsNothing);
        await t.pump(const Duration(seconds: 9));
        await beat();
        expect(find.text('Type the song'), findsNothing);
        await t.ensureVisible(find.bySemanticsLabel('Record'));
        await t.tap(find.bySemanticsLabel('Record'));
        await beat();
        await t.tap(find.bySemanticsLabel('Stop'));
        await beat();
        expect(find.bySemanticsLabel('Stop playing'), findsOneWidget);
        expect(find.text('Type the song'), findsOneWidget);
        expect(find.text('2 chances'), findsOneWidget);
      },
    );
    cpu
      ..act(ids[0], copy, 1)
      ..act(ids[0], {'guess': 'Kesariya'}, 1);
    h.put(m: cpu);
    await shoot(
      t,
      '18-ulta-last-chance',
      () => const RoomScreen(),
      on: ['phone'],
      then: (t) async => expect(find.text('Last chance'), findsNothing, reason: 'the tape comes first after coming back'),
    );
    cpu.act(ids[0], {'out': true}, 1);
    h.put(m: cpu);
    await shoot(t, '18-ulta-end', () => const RoomScreen(), on: ['phone', 'small']);
    // The singer follows the others.
    final judge = game(ids)
      ..act(ids[0], song, 1)
      ..act(ids[2], copy, 1)
      ..act(ids[2], {'guess': 'THH'}, 1);
    h.put(m: judge);
    await shoot(t, '18-ulta-judge', () => const RoomScreen(), on: ['phone', 'small'], then: (t) async => expect(find.text('Right!'), findsOneWidget));
    await t.pump(const Duration(seconds: 25));
  });
  testWidgets('guess', (t) async {
    await show(t, '13-guess-hide', 'guess', 1, (m) => playing(m) && (m.game as Guess).secrets.isEmpty);
    await show(t, '13-guess', 'guess', 2, (m) => playing(m) && (m.game as Guess).tries.length == 3);
    await show(t, '13-guess-end', 'guess', 1, (m) => m.phase == Phase.roundEnd, on: ['phone']);
  });
  testWidgets('stone paper scissors', (t) async {
    await show(t, '14-rps', 'rps', 1, (m) => playing(m) && !(m.game as Rps).show);
    await show(t, '14-rps-show', 'rps', 1, (m) => playing(m) && (m.game as Rps).show && (m.game as Rps).hands.values.toSet().length == 2);
    await show(t, '14-rps-8', 'rps', 7, (m) => playing(m) && (m.game as Rps).show, on: ['small', 'phone']);
  });
  testWidgets('doodle', (t) async {
    bool step(Match m, String s) => playing(m) && (m.game as Doodle).step == s;
    await show(t, '15-doodle-pick', 'doodle', 2, (m) => step(m, 'pick'));
    await show(t, '15-doodle-draw', 'doodle', 2, (m) => step(m, 'draw'));
    await show(t, '15-doodle-vote', 'doodle', 3, (m) => step(m, 'vote'));
    await show(t, '15-doodle-vote-2', 'doodle', 1, (m) => step(m, 'vote'));
    await show(t, '15-doodle-end', 'doodle', 7, (m) => m.phase == Phase.roundEnd, on: ['small', 'phone']);
  });
  testWidgets('match end', (t) async {
    await show(t, '16-end', 'rps', 3, (m) => m.phase == Phase.matchEnd);
    await show(t, '16-end-8', 'rps', 7, (m) => m.phase == Phase.matchEnd, on: ['small', 'phone']);
  });
}
