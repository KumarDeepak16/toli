import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:toli/core/app.dart';
import 'package:toli/games/bingo.dart';
import 'package:toli/games/doodle.dart';
import 'package:toli/games/game.dart';
import 'package:toli/games/guess.dart';
import 'package:toli/games/rps.dart';
import 'package:toli/games/sketches.dart';
import 'package:toli/games/tictactoe.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/game_screen.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/room_screen.dart';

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
    Sound.extra = ['my-win-Boom_shaka', 'my-any-Aayein'];
    await shoot(t, '10-board', () => const RoomScreen(), on: ['phone', 'small'], then: (t) => t.tap(find.byIcon(SolarIconsBold.musicNote)));
    Sound.extra = const [];
  });
  testWidgets('bingo', (t) async {
    await show(t, '12-bingo-setup', 'bingo', 2, (m) => playing(m) && (m.game as Bingo).setup);
    await show(t, '12-bingo', 'bingo', 3, (m) => playing(m) && (m.game as Bingo).called.length == 13);
    await show(t, '12-bingo-8', 'bingo', 7, (m) => playing(m) && (m.game as Bingo).called.length == 9, on: ['small', 'phone']);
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
