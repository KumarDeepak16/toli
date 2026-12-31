import 'dart:io';
import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:toli/core/app.dart';
import 'package:toli/core/level.dart';
import 'package:toli/games/arcade.dart';
import 'package:toli/games/bingo.dart';
import 'package:toli/games/doodle.dart';
import 'package:toli/games/game.dart';
import 'package:toli/games/ludo.dart';
import 'package:toli/games/rps.dart';
import 'package:toli/games/sketches.dart';
import 'package:toli/games/snakes.dart';
import 'package:toli/games/sort.dart';
import 'package:toli/games/tictactoe.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/buddy.dart';
import 'package:toli/ui/die.dart';
import 'package:toli/ui/ink.dart';
import 'package:toli/ui/game_screen.dart';
import 'package:toli/ui/games/arcade_view.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/room_screen.dart';
import 'package:toli/ui/theme.dart';

import 'stage.dart';

/// A stage that also plays the moves of this phone.
class _Live extends StageHost {
  _Live(super.me, super.files);
  late Match m;
  final List<Json> sent = [];
  @override
  void act(Json a) {
    sent.add(a);
    m.act(me.id, a, sent.length * 1000);
    if (m.game.news) put(m: m);
  }
}

void main() {
  setUpAll(() async {
    await loadFonts();
    await openStore();
  });

  bool playing(Match m) => m.phase == Phase.play;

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
    int ms = 1600,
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
      ms: ms,
      on: on,
      then: (t) async {
        final cell = find.byWidgetPredicate((w) => w is Tap && RegExp(r'^\d+(, marked)?$').hasMatch(w.label ?? ''));
        if (kind == 'bingo' && playing(m)) expect(t.getSize(cell.first).shortestSide, greaterThan(36), reason: '$name numbers are too small to tap');
        final board = find.byType(Board);
        if (board.evaluate().isNotEmpty) expect(t.getSize(board).shortestSide, greaterThan(170), reason: '$name board is too small to tap');
      },
    );
  }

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
    ]..sort();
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
        Future<void> settle() async {
          for (var i = 0; i < 6; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
        }

        int tab() => t.widget<Choice>(find.byType(Choice)).picked;
        final pages = find.byType(PageView);
        final half = t.getSize(pages).height;
        expect(tab(), 1, reason: 'nothing sent yet, so it opens on the winning side');
        await t.longPress(find.text('Jhukega nahi'));
        await t.pump();
        expect(store.pins, ['my-win-Jhukega_nahi']);

        // A swipe to the left is the next page, and what is sent there turns up under Recent.
        await t.fling(pages, const Offset(-200, 0), 1000);
        await settle();
        expect(tab(), 2);
        await t.drag(pages, const Offset(0, -400));
        await settle();
        await t.tap(find.text('Sad trombone').hitTestable());
        await t.pump();
        expect(store.recent, ['trombone']);
        await t.tap(find.text('Recent'));
        await settle();
        expect(tab(), 0);
        expect(find.text('Sad trombone').hitTestable(), findsOneWidget);
        expect(find.text('Jhukega nahi').hitTestable(), findsOneWidget);

        // Pulled up it is taller, pulled down it is half again, and once more puts it away.
        final top = find.bySemanticsLabel(RegExp('^(Bigger|Smaller)'));
        await t.fling(top, const Offset(0, -200), 1500);
        await settle();
        expect(t.getSize(pages).height, greaterThan(half * 1.5));
        await t.fling(top, const Offset(0, 100), 1500);
        await settle();
        expect(t.getSize(pages).height, half);
        await t.fling(top, const Offset(0, 60), 1500);
        await settle();
        expect(pages, findsNothing);
        await t.tap(find.byIcon(SolarIconsBold.musicNote));
        await settle();
      },
    );
    store.pin('my-win-Jhukega_nahi');
    expect(store.pins, isEmpty);
    Sound.extra = const [];
  });
  testWidgets('bingo', (t) async {
    await show(t, '12-bingo-setup', 'bingo', 2, (m) => playing(m) && (m.game as Bingo).setup);
    await show(t, '12-bingo', 'bingo', 3, (m) => playing(m) && (m.game as Bingo).called.length == 13);
    await show(t, '12-bingo-cards', 'bingo', 3, (m) => m.phase == Phase.roundEnd, on: ['small', 'phone']);
    await show(t, '12-bingo-end', 'bingo', 3, (m) => m.phase == Phase.matchEnd, on: ['phone']);
    await t.pump(const Duration(seconds: 1));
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
  testWidgets('snakes and ladders: the board, a bite and a climb play without a hitch', (t) async {
    Snakes g(Match m) => m.game as Snakes;
    await show(t, '19-snakes', 'snakes', 3, (m) => playing(m) && g(m).step == 'roll' && g(m).moves > 14);
    await show(t, '19-snakes-start', 'snakes', 5, (m) => playing(m) && g(m).step == 'roll' && g(m).moves > 1, on: ['small', 'phone']);
    await t.runAsync(loadArt);
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(2).toList());
    currentRoom.value = h;
    final ids = [for (final p in h.players.value) p.id];
    final m = Match(id: 'live', kind: 'snakes', bestOf: 1, opts: {}, seats: ids, bots: {for (final s in ids) s: 2}, rng: Random(4))..begin(0);
    m.wake(m.wakeAt!);
    h.put(m: m);
    final key = GlobalKey();
    t.view
      ..physicalSize = phones['phone']! * 2
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: theme(),
          home: const Toaster(child: RoomScreen()),
        ),
      ),
    );
    final seen = <String>{};
    for (var i = 0; i < 400 && seen.length < 2; i++) {
      final moves = g(m).moves;
      m.wake(m.wakeAt!);
      h.put(m: m);
      final last = g(m).last;
      final what = g(m).moves == moves || last == null
          ? null
          : last['end'] as int < (last['to'] as int)
          ? 'bite'
          : last['end'] as int > (last['to'] as int)
          ? 'climb'
          : null;
      for (var f = 0; f < 38; f++) {
        await t.pump(const Duration(milliseconds: 80));
        // Pictures of the bite, to look at.
        final ms = f * 80 - ((last?['to'] as int? ?? 0) - (last?['from'] as int? ?? 0)) * Snakes.hopMs;
        if (what == null || !seen.contains(what) && ms > 0 && (ms ~/ 80) % 4 == 2 && ms < 1900) {
          if (what != null) await snap(t, key, '19-$what-${ms ~/ 80}');
        }
      }
      if (what != null) seen.add(what);
      expect(t.takeException(), isNull);
    }
    expect(seen, {'bite', 'climb'});
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
  testWidgets('sharbat: pour, take back, finish a table, give up', (t) async {
    Sort g(Match m) => m.game as Sort;
    await show(t, '20-sort', 'sort', 3, (m) => playing(m));
    await show(t, '20-sort-alone', 'sort', 0, (m) => playing(m), opts: {'up': 1}, on: ['small', 'phone']);
    expect(find.textContaining('Table'), findsNothing);
    await show(t, '20-sort-hard', 'sort', 7, (m) => playing(m), opts: {'level': 2}, on: ['small', 'phone']);
    await t.runAsync(loadArt);
    final h = _Live(store.profile!, stageFiles())..put(people: friends.take(1).toList());
    currentRoom.value = h;
    final ids = [for (final p in h.players.value) p.id], me = h.me.id;
    final m = Match(id: 'live', kind: 'sort', bestOf: 1, opts: {}, seats: ids, bots: {}, rng: Random(4))..begin(0);
    m.wake(m.wakeAt!);
    h
      ..m = m
      ..put(m: m);
    final key = GlobalKey();
    t.view
      ..physicalSize = phones['phone']! * 2
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: theme(),
          home: const Toaster(child: RoomScreen()),
        ),
      ),
    );
    Future<void> wait(int ms) async {
      for (var i = 0; i < ms; i += 50) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await wait(1200);
    final sem = t.ensureSemantics();
    Future<void> tap(int i) async {
      final n = find.semantics.byLabel(RegExp('^Glass ${i + 1},')).evaluate().single;
      // Pressed like a screen reader does. Fingers are tried by hand.
      t.binding.performSemanticsAction(SemanticsActionEvent(type: SemanticsAction.tap, nodeId: n.id, viewId: t.view.viewId));
      await t.pump();
    }

    final first = Sort.copy(g(m).tables.first), plan = Sort.solve(first)!;
    await tap(plan.first.$1);
    await tap(plan.first.$2);
    await wait(250);
    await snap(t, key, '20-sort-pour');
    await wait(500);
    expect(h.sent.last, {'a': plan.first.$1, 'b': plan.first.$2});
    await t.tap(find.text('Undo'));
    await wait(100);
    expect('${(m.view(me, 0)['g'] as Map)['glasses']}', '$first');
    for (final (a, b) in plan) {
      await tap(a);
      await tap(b);
      await wait(620);
    }
    await snap(t, key, '20-sort-done');
    expect(find.text('Table 1 of 3'), findsOneWidget, reason: 'a moment to look at the full glasses');
    await wait(1500);
    expect(find.text('Table 2 of 3'), findsOneWidget);
    await t.tap(find.text('Give up'));
    await wait(600);
    await t.tap(find.text('Give up').last);
    await wait(600);
    expect(find.text('You gave up'), findsOneWidget);
    expect(find.text('One is still sorting'), findsOneWidget);
    sem.dispose();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
  testWidgets('sharbat alone: table after table, each with more, and it is remembered', (t) async {
    await t.runAsync(loadArt);
    final h = _Live(store.profile!, stageFiles())..put(people: []);
    currentRoom.value = h;
    final m = Match(id: 'live', kind: 'sort', bestOf: 1, opts: const {'up': 0}, seats: [h.me.id], bots: {}, rng: Random(4))..begin(0);
    m.wake(m.wakeAt!);
    h
      ..m = m
      ..put(m: m);
    await t.pumpWidget(
      MaterialApp(
        theme: theme(),
        home: const Toaster(child: RoomScreen()),
      ),
    );
    Future<void> wait(int ms) async {
      for (var i = 0; i < ms; i += 50) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await wait(1200);
    final sem = t.ensureSemantics(), g = m.game as Sort;
    for (var table = 0; table < 3; table++) {
      expect(find.text('${3 + table} sharbats'), findsOneWidget);
      if (table == 1) {
        final was = '${g.tables.last}';
        await t.tap(find.text('New one'));
        await wait(900);
        expect('${g.tables.last}', isNot(was));
      }
      for (final (a, b) in Sort.solve(g.tables.last)!) {
        for (final i in [a, b]) {
          final n = find.semantics.byLabel(RegExp('^Glass ${i + 1},')).evaluate().single;
          t.binding.performSemanticsAction(SemanticsActionEvent(type: SemanticsAction.tap, nodeId: n.id, viewId: t.view.viewId));
          await t.pump();
        }
        await wait(620);
      }
      await wait(1700);
      expect(store.best('sharbat'), table + 1);
    }
    expect(find.textContaining('Table'), findsNothing);
    expect(m.phase, Phase.play);
    sem.dispose();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
  testWidgets('the ball of words turns under the finger, never ends, and a tap picks', (t) async {
    await t.runAsync(loadArt);
    final h = _Live(store.profile!, stageFiles())..put(people: friends.take(1).toList());
    currentRoom.value = h;
    final m = Match(id: 'live', kind: 'doodle', bestOf: 1, opts: {}, seats: [for (final p in h.players.value) p.id], bots: {}, rng: Random(4))..begin(0);
    m.wake(m.wakeAt!);
    h
      ..m = m
      ..put(m: m);
    await t.pumpWidget(
      MaterialApp(
        theme: theme(),
        home: const Toaster(child: RoomScreen()),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final ball = find.byType(Flow), size = t.getSize(ball), mid = t.getCenter(ball);
    expect(size.height, greaterThan(200));
    for (final by in const [Offset(-300, 40), Offset(120, -260), Offset(-400, -300)]) {
      for (var i = 0; i < 6; i++) {
        await t.dragFrom(mid, by);
        await t.pump(const Duration(milliseconds: 60));
      }
    }
    expect(t.takeException(), isNull);
    // Hold it still, then tap whatever is in the middle.
    await t.pump(const Duration(milliseconds: 50));
    String? word;
    for (var dy = 0.0; dy < 60 && word == null; dy += 12) {
      for (var dx = 0.0; dx < 120 && word == null; dx += 20) {
        await t.tapAt(mid + Offset(dx, dy));
        await t.pump();
        word = h.sent.lastOrNull?['word'] as String?;
      }
    }
    expect(words, contains(word));
    expect((m.game as Doodle).word, word);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
  testWidgets('alone there is no start screen and no lone face on top', (t) async {
    for (final kind in ['sort', 'tower']) {
      final h = StageHost(store.profile!, stageFiles())..put(people: []);
      currentRoom.value = h;
      final m = Match(id: 'solo', kind: kind, bestOf: 1, opts: {}, seats: [h.me.id], bots: {}, rng: Random(1))..begin(0);
      expect(m.wakeAt, 0, reason: 'nothing to wait for');
      h.put(m: m);
      await shoot(
        t,
        '16-start-$kind',
        () => const RoomScreen(),
        on: ['phone'],
        then: (t) async {
          expect(find.byType(Seats), findsNothing);
          expect(find.text(infoOf(kind).tagline), findsNothing);
          m.wake(0);
          h.put(m: m);
          await t.pump(const Duration(milliseconds: 300));
          expect(m.phase, Phase.play);
          expect(find.byType(Buddy), findsNothing);
          expect(find.text('Everyone starts together'), findsNothing);
          // A stuck page can be opened again without leaving the room.
          if (kind == 'tower') {
            await t.tap(find.byIcon(SolarIconsBold.menuDots));
            await t.pump();
            await t.pump(const Duration(milliseconds: 500));
            await t.tap(find.text('Reload the game'));
            await t.pump();
            await t.pump(const Duration(milliseconds: 500));
            expect(currentRoom.value, h);
            expect(find.byType(ArcadeView), findsOneWidget);
          }
        },
      );
    }
  });
  testWidgets('alone at Tower: no rivals, your own best', (t) async {
    final h = StageHost(store.profile!, stageFiles())..put(people: []);
    currentRoom.value = h;
    final m = Match(id: 'solo', kind: 'tower', bestOf: 1, opts: {}, seats: [h.me.id], bots: {}, rng: Random(1))..begin(0);
    for (var i = 0; i < 3; i++) {
      m.wake(m.wakeAt!);
    }
    expect((m.game as Arcade).step, 'run');
    m
      ..act(h.me.id, {'score': 275}, 1)
      ..act(h.me.id, {'score': 275, 'over': true}, 2);
    expect(m.phase, Phase.matchEnd);
    newBest.value = store.beat('tower', 275);
    h.put(m: m);
    await shoot(t, '16-solo', () => const RoomScreen(), on: ['phone', 'small'], then: (t) async => expect(find.text('New best! 275'), findsOneWidget));
    expect(store.beat('tower', 200), isFalse);
    newBest.value = false;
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
      final die = t.getRect(find.byWidgetPredicate((w) => w is CustomPaint && '${w.painter.runtimeType}' == 'Dice'));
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
  testWidgets('the die rolls the way it is pushed', (t) async {
    var rolls = 0;
    double? way() => (t.widget<CustomPaint>(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is Dice)).painter! as Dice).way;
    Future<void> pad(int seed) => t.pumpWidget(
      MaterialApp(
        home: Center(
          child: DicePad(
            const AlwaysStoppedAnimation(.3),
            const AlwaysStoppedAnimation(0),
            from: 1,
            to: 4,
            seed: seed,
            color: C.coral,
            full: true,
            text: 'Roll',
            onRoll: () => rolls++,
          ),
        ),
      ),
    );
    await pad(0);
    final die = t.getCenter(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is Dice));
    for (final (i, (push, angle)) in <(Future<void> Function(), double?)>[
      (() => t.dragFrom(die, const Offset(90, 0)), 0),
      (() => t.dragFrom(die, const Offset(0, -90)), -pi / 2),
      (() => t.tapAt(die - const Offset(34, 0)), pi),
      (() => t.tapAt(die), null),
    ].indexed) {
      await push();
      expect(rolls, i + 1, reason: 'one push, one throw');
      await pad(i + 1);
      angle == null ? expect(way(), isNull) : expect((cos(way()! - angle)), closeTo(1, .02));
    }
    // Somebody else's throw goes its own way.
    await t.dragFrom(die, const Offset(90, 0));
    await pad(8);
    await pad(9);
    expect(way(), isNull);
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
    await show(t, '17-count', 'tower', 7, (m) => at(m, 'go'));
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
  });
  testWidgets('doodle colours: the one in use opens into its shades', (t) async {
    final ink = Drawing();
    await shoot(
      t,
      '15-doodle-tools',
      () => Scaffold(
        body: Center(
          child: Padding(padding: const EdgeInsets.all(16), child: InkTools(ink)),
        ),
      ),
      then: (t) async {
        ink.pick(pen: 0);
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        await t.tap(find.bySemanticsLabel('White'));
        expect(ink.pen, 9);
        expect(find.bySemanticsLabel('Dark Red'), findsNothing);
        await t.tap(find.bySemanticsLabel('Red'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        await t.tap(find.bySemanticsLabel('Dark Red'));
        expect(ink.pen, 17);
      },
    );
  });
  testWidgets('doodle', (t) async {
    bool step(Match m, String s) => playing(m) && (m.game as Doodle).step == s;
    await show(t, '15-doodle-pick', 'doodle', 2, (m) => step(m, 'pick'));
    await show(t, '15-doodle-draw', 'doodle', 2, (m) => step(m, 'draw'));
    await show(t, '15-doodle-vote', 'doodle', 3, (m) => step(m, 'vote'));
    await show(t, '15-doodle-vote-2', 'doodle', 1, (m) => step(m, 'vote'));
    await show(t, '15-doodle-end', 'doodle', 7, (m) => m.phase == Phase.roundEnd, on: ['small', 'phone']);
  });
  testWidgets('one tap is one vote, and it shows at once', (t) async {
    final h = _Live(store.profile!, stageFiles())..put(people: friends.take(2).toList());
    currentRoom.value = h;
    final ids = [for (final p in h.players.value) p.id];
    h
      ..m = play('doodle', ids, (m) => playing(m) && (m.game as Doodle).step == 'vote')
      ..put(m: h.m);
    // The host's answer is slow, or never comes.
    final silent = StageHost(store.profile!, stageFiles())..put(people: friends.take(2).toList(), m: h.m);
    for (final StageHost room in [h, silent]) {
      currentRoom.value = room;
      await t.runAsync(loadArt);
      await t.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: theme(),
          home: const Toaster(child: RoomScreen()),
        ),
      );
      await t.pump(const Duration(seconds: 2));
      await t.tap(find.text('Vote').first);
      await t.pump();
      expect(find.text('Voted'), findsOneWidget);
      expect(find.text('Vote is in'), findsOneWidget);
    }
    expect(h.sent.where((a) => a.containsKey('vote')), hasLength(1));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
  testWidgets('match end', (t) async {
    await show(t, '16-end', 'bingo', 3, (m) => m.phase == Phase.matchEnd);
    await show(t, '16-end-8', 'bingo', 7, (m) => m.phase == Phase.matchEnd, on: ['small', 'phone']);
    // The points fly off by themselves.
    for (final up in [false, true]) {
      earned.value = 46;
      leveledUp.value = up ? Level.of(store.score) : null;
      addTearDown(() {
        earned.value = 0;
        leveledUp.value = null;
      });
      await t.pumpWidget(const SizedBox());
      await show(t, '16-end-points${up ? '-level' : ''}', 'ttt', 1, (m) => m.phase == Phase.matchEnd, on: ['phone'], ms: 1700);
    }
  });
}
