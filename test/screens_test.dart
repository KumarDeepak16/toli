import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/core/app.dart';
import 'package:toli/games/game.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/about.dart';
import 'package:toli/ui/chat.dart';
import 'package:toli/ui/history.dart';
import 'package:toli/ui/home.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/profile.dart';
import 'package:toli/ui/room_screen.dart';
import 'package:toli/ui/settings.dart';
import 'package:toli/ui/setup.dart';
import 'package:toli/ui/splash.dart';

import 'stage.dart';

void main() {
  setUpAll(() async {
    await loadFonts();
    await openStore();
  });

  StageHost host(int people) {
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(people).toList());
    currentRoom.value = h;
    return h;
  }

  testWidgets('splash', (t) => shoot(t, '01-splash', () => const Splash(), ms: 1200));
  testWidgets('profile', (t) => shoot(t, '02-profile', () => const ProfileEdit(first: true)));
  testWidgets('home', (t) => shoot(t, '03-home', () => const Home()));
  testWidgets(
    'setup solo',
    (t) => shoot(
      t,
      '04-setup',
      () => Builder(
        builder: (c) => Scaffold(
          body: Center(child: Pill('open', onTap: () => sheet<void>(c, (_) => SetupSheet(games[0], solo: true)))),
        ),
      ),
      then: (t) => t.tap(find.text('open')),
    ),
  );
  testWidgets('lobby', (t) async {
    host(3);
    await shoot(t, '05-lobby', () => const RoomScreen());
    host(7);
    await shoot(t, '05-lobby-full', () => const RoomScreen(), on: ['small', 'phone']);
  });
  testWidgets('history, settings, about', (t) async {
    await shoot(t, '06-history-empty', () => const HistoryScreen(), on: ['phone']);
    final h = host(3);
    final all = [for (final p in h.players.value) p.id];
    for (final (i, k) in ['ttt', 'doodle', 'bingo', 'rps', 'guess'].indexed) {
      final m = play(k, k == 'ttt' ? all.take(2).toList() : all, (m) => m.phase == Phase.matchEnd, seed: i);
      store.addMatch(MatchView(m.view(h.me.id, 0)), [for (final id in m.all) h.player(id)!], 'x');
    }
    await shoot(t, '06-history', () => const HistoryScreen());
    await shoot(t, '07-settings', () => const SettingsScreen());
    await shoot(t, '08-about', () => const AboutScreen());
  });
  testWidgets('chat', (t) async {
    final h = host(3);
    final [a, k, _] = friends.take(3).toList();
    var n = 0;
    void add(Player p, String kind, Object body) => h.chat.put(ChatMsg(randomId(), p.id, kind, body, at: 1766800000000 + n * 60000, seq: ++n), mine: true);
    add(a, 'text', 'Who drew the mango?');
    add(a, 'text', 'That was clearly a potato');
    add(h.me, 'text', 'Excuse me, it had a leaf');
    add(k, 'sticker', 5);
    add(h.me, 'doodle', [
      [2, 60, 300, 500, 420, 300, 640, 320, 720, 560, 560, 740, 380, 700, 300, 500],
      [3, 34, 560, 300, 640, 180, 760, 160],
    ]);
    add(k, 'file', {'id': randomId(), 'name': 'winning-strategy-final-v7.pdf', 'size': 2400000, 'mime': 'application/pdf'});
    await shoot(t, '09-chat', () => ChatScreen(h));
  });
  testWidgets('very long chat stays lazy', (t) async {
    final h = host(1);
    for (var i = 1; i <= 5000; i++) {
      h.chat.put(ChatMsg(randomId(), i.isEven ? h.me.id : friends[0].id, 'text', 'Message number $i', at: i, seq: i), mine: true);
    }
    await t.pumpWidget(MaterialApp(home: Toaster(child: ChatScreen(h))));
    await t.pump();
    expect(find.text('Message number 5000'), findsOneWidget);
    expect(find.textContaining('Message number').evaluate().length, lessThan(40));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
}
