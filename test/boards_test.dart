import 'dart:io';
import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:toli/core/app.dart';
import 'package:toli/core/post.dart';
import 'package:toli/games/arcade.dart';
import 'package:toli/games/bingo.dart';
import 'package:toli/games/doodle.dart';
import 'package:toli/games/game.dart';
import 'package:toli/games/guess.dart';
import 'package:toli/games/ludo.dart';
import 'package:toli/games/rps.dart';
import 'package:toli/games/sketches.dart';
import 'package:toli/games/tictactoe.dart';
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
  testWidgets('the die rolls on every phone, also in battery saver and with system animations off', (t) async {
    addTearDown(() {
      t.platformDispatcher.clearAccessibilityFeaturesTestValue();
      Calm.device(false);
    });
    for (final (name, saver, off) in [('plain', false, false), ('battery saver', true, false), ('animations off', false, true)]) {
      t.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(disableAnimations: off);
      Calm.device(saver);
      final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(1).toList());
      currentRoom.value = h;
      final me = h.me.id;
      final m = Match(id: 'roll', kind: 'ludo', bestOf: 1, opts: {}, seats: [me, friends[0].id], bots: {}, rng: Random(4))..begin(0);
      m.wake(m.wakeAt!);
      h.put(m: m);
      final key = GlobalKey();
      await t.runAsync(loadArt);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(key: UniqueKey(), theme: theme(), home: const RoomScreen()),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      expect(m.act(me, {'roll': true}, 1), isNull);
      h.put(m: m);
      await t.pump();
      final seen = <String>{};
      final die = t.getRect(find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == '_Die'));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 120));
        await t.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
          final all = (await img.toByteData())!.buffer.asUint8List(), cut = StringBuffer();
          for (var y = die.top.toInt(); y < die.bottom; y += 3) {
            for (var x = die.left.toInt(); x < die.right; x += 3) {
              cut.write('${all[(y * img.width + x) * 4 + 1]},');
            }
          }
          seen.add('$cut');
        });
      }
      expect(seen.length, greaterThan(4), reason: '$name: the die should look different in each moment of a roll');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    }
  });
  testWidgets('rewind (ulta): record, send, try, guess, answer', (t) async {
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
    Match game(List<String> seats) {
      final m = Match(id: 'u', kind: 'ulta', bestOf: 1, opts: {}, seats: seats, bots: {}, rng: Random(2))..begin(0);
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
        expect(find.text('Send the rewind'), findsOneWidget);
        expect(find.byType(TextField), findsNothing, reason: 'no name to write');
      },
    );
    // The other side is done, or still at it.
    Json song(String by) => {'tape': 'tape-${by * 32}'};
    h.put(m: game([ids[0], ids[1]])..act(ids[0], song('a'), 1));
    await shoot(
      t,
      '18-ulta-wait',
      () => const RoomScreen(),
      on: ['phone'],
      then: (t) async {
        expect(find.text('Asha is singing'), findsOneWidget);
        await t.tap(find.bySemanticsLabel('Voice, sounds and chat'));
      },
    );
    // The tapes changed hands: play theirs, sing it, play mine, guess. Asha guesses mine meanwhile.
    late Match both;
    await shoot(
      t,
      '18-ulta-guess',
      () {
        h.put(m: game([ids[0], ids[1]]));
        return const RoomScreen();
      },
      then: (t) async {
        final key = SoundPost.now!.keepTape(tone(64000));
        both = game([ids[0], ids[1]])
          ..act(ids[0], song('a'), 1)
          ..act(ids[1], {'tape': key}, 1)
          ..act(ids[1], {'guess': 'Kesariya'}, 1);
        h.put(m: both);
        await t.pump();
        for (var i = 0; i < 4; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await t.pump();
        }
        await beat();
        expect(find.text('Kesariya?'), findsOneWidget);
        expect(find.text('Right'), findsOneWidget);
        expect(find.text('Type the song'), findsOneWidget);
        // Theirs is only there in reverse.
        await t.tap(find.bySemanticsLabel('Play: Rewind of Asha'));
        await beat();
        await t.tap(find.bySemanticsLabel('Stop: Rewind of Asha'));
        await t.ensureVisible(find.bySemanticsLabel('Record'));
        await t.tap(find.bySemanticsLabel('Record'));
        await beat();
        await t.tap(find.bySemanticsLabel('Stop'));
        await beat();
        await t.tap(find.bySemanticsLabel('Play rewind, your recording'));
        await beat();
        expect(find.bySemanticsLabel('Stop playing'), findsOneWidget);
        expect(find.text('Which song did Asha sing?'), findsOneWidget);
      },
    );
    // My own guess waits for Asha.
    both.act(ids[0], {'guess': 'Tum hi ho'}, 1);
    h.put(m: both);
    await shoot(
      t,
      '18-ulta-checking',
      () => const RoomScreen(),
      on: ['phone', 'small'],
      then: (t) async {
        expect(find.text('Asha is checking'), findsOneWidget);
        expect(find.text('Type the song'), findsNothing);
      },
    );
    both
      ..act(ids[1], {'ok': true}, 1)
      ..act(ids[0], {'ok': false}, 1)
      ..act(ids[1], {'guess': 'Another'}, 1)
      ..act(ids[0], {'ok': false}, 1);
    expect(both.phase, Phase.matchEnd);
    expect(both.matchWinners, [ids[0]]);
    await t.pump(const Duration(seconds: 25));
  });
  testWidgets('guess', (t) async {
    await show(t, '13-guess-hide', 'guess', 1, (m) => playing(m) && (m.game as Guess).secrets.isEmpty);
    await show(t, '13-guess', 'guess', 2, (m) => playing(m) && (m.game as Guess).tries.length == 3);
    await show(t, '13-guess-end', 'guess', 1, (m) => m.phase == Phase.roundEnd, on: ['phone']);
  });
  testWidgets('hands are thrown in battery saver too', (t) async {
    addTearDown(() => Calm.device(false));
    Calm.device(true);
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(1).toList());
    currentRoom.value = h;
    final ids = [for (final p in h.players.value) p.id];
    h.put(m: play('rps', ids, (m) => playing(m) && !(m.game as Rps).show));
    await t.pumpWidget(MaterialApp(theme: theme(), home: const RoomScreen()));
    await t.pump(const Duration(seconds: 1));
    h.put(m: play('rps', ids, (m) => playing(m) && (m.game as Rps).show));
    await t.pump();
    final said = <String>{};
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
      said.add(t.widgetList<Status>(find.byType(Status)).first.text);
    }
    expect(said.length, greaterThan(2), reason: 'it counts while the fists pump: $said');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });
  testWidgets('games everyone plays at once: places, countdown, out', (t) async {
    bool at(Match m, String step) => playing(m) && (m.game as Arcade).step == step;
    for (final k in Arcade.kinds) {
      await show(t, '17-$k', k, 3, (m) => at(m, 'run') && (m.game as Arcade).scores.values.where((n) => n > 60).length > 1, on: ['phone']);
    }
    await show(t, '17-maze', 'maze', 7, (m) => at(m, 'run'));
    await show(t, '17-count', '2048', 7, (m) => at(m, 'go'));
    await show(t, '17-out', 'tower', 7, (m) => at(m, 'run') && (m.game as Arcade).done.contains(store.profile!.id), on: ['phone', 'small']);
  });
  testWidgets('out of Tower: the others come on screen, one after the other', (t) async {
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(3).toList());
    currentRoom.value = h;
    final ids = [for (final p in h.players.value) p.id], me = h.me.id;
    final m = play('tower', ids, (m) => playing(m) && (m.game as Arcade).step == 'run');
    final g = m.game as Arcade;
    g.scores.addAll({ids[1]: 50, ids[2]: 90, ids[3]: 20});
    h.put(m: m);
    await t.pumpWidget(MaterialApp(theme: theme(), home: const RoomScreen()));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Watching'), findsNothing, reason: 'still playing');
    g.done.add(me);
    h.put(m: m);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('You are out'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1600));
    expect(find.text('You are out'), findsNothing);
    expect(find.text(friends[1].name), findsOneWidget, reason: 'the best one first');
    await t.tap(find.bySemanticsLabel('Watch the next one'));
    await t.pump();
    expect(find.text(friends[1].name), findsNothing);
    // Whoever is on screen goes out: the next one follows by itself, and alone there is nobody to turn to.
    g.done.addAll([ids[1], ids[3]]);
    h.put(m: m);
    await t.pump();
    await t.pump(const Duration(milliseconds: 1600));
    expect(find.text(friends[1].name), findsOneWidget);
    expect(find.bySemanticsLabel('Watch the next one'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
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
