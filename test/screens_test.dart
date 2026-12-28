import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:toli/core/app.dart';
import 'package:toli/core/store.dart';
import 'package:toli/games/game.dart';
import 'package:toli/main.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/about.dart';
import 'package:toli/ui/chat.dart';
import 'package:toli/ui/home.dart';
import 'package:toli/ui/invite.dart';
import 'package:toli/ui/rules.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/profile.dart';
import 'package:toli/ui/room_screen.dart';
import 'package:toli/ui/setup.dart';
import 'package:toli/ui/splash.dart';

import 'package:toli/net/talk.dart';

import 'package:toli/ui/theme.dart';
import 'package:toli/ui/voice.dart';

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

  testWidgets('splash', (t) => shoot(t, '01-splash', () => const Splash(), ms: 2200));
  testWidgets('an invite ends the splash at once', (t) async {
    addTearDown(() => invited.value = null);
    for (final early in [true, false]) {
      splashDone = false;
      invited.value = early ? 'K7M29QXA' : null;
      await t.pumpWidget(MaterialApp(key: UniqueKey(), theme: theme(), home: const Splash()));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(splashDone, early);
      invited.value = 'K7M29QXA';
      await t.pump();
      await t.pump();
      expect(splashDone, true);
    }
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('profile', (t) => shoot(t, '02-profile', () => const ProfileEdit(first: true)));
  testWidgets('settings: share the app', (t) async {
    final sent = <Object?>[];
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      sent.add((c.arguments as Map)['text']);
      return 'done';
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await shoot(
      t,
      '07-settings-share',
      () => const Home(),
      then: (t) async {
        await t.tap(find.byIcon(SolarIconsOutline.settings));
        await t.pump(const Duration(seconds: 1));
        await t.scrollUntilVisible(find.text('About Toli'), 200, scrollable: find.byType(Scrollable).last);
        await t.tap(find.text('Share this app'));
      },
    );
    expect(sent, isNotEmpty);
    expect(sent.first, contains('https://toli.1619.in'));
  });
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
  testWidgets('one or more CPUs can be picked, and added to a room', (t) async {
    Setup? got;
    Widget sheetWith(SetupSheet s) => MaterialApp(
      theme: theme(),
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(child: Pill('open', onTap: () async => got = await sheet<Setup>(c, (_) => s))),
        ),
      ),
    );
    Future<void> open(SetupSheet s) async {
      t.view.physicalSize = const Size(393 * 2, 1400 * 2);
      t.view.devicePixelRatio = 2;
      await t.pumpWidget(sheetWith(s));
      await t.tap(find.text('open'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }

    Future<void> start() async {
      await t.tap(find.text('Start'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }

    final ludo = games.firstWhere((g) => g.kind == 'ludo');
    await open(SetupSheet(ludo, solo: true));
    expect(find.textContaining('4 players'), findsOneWidget, reason: 'a full Ludo board to begin with');
    for (final (i, left) in [(0, 2), (1, 1), (2, 1)]) {
      await t.tap(find.text(rivals[i].name));
      await t.pump();
      expect(find.textContaining('CPUs'), left > 1 ? findsOneWidget : findsNothing, reason: 'the last one cannot be taken away');
    }
    await start();
    expect(got!.rivals, {2});

    await open(SetupSheet(games.firstWhere((g) => g.kind == 'ttt'), solo: true));
    await t.tap(find.text(rivals[0].name));
    await t.pump();
    await start();
    expect(got!.rivals, {0}, reason: 'two at the board, so one CPU');

    final h = host(1);
    await open(SetupSheet(ludo, players: h.players.value, me: h.me.id, onCpu: () => h.addBot('Golu', rivals[0].look, 0) == null ? h.players.value.last : null));
    await t.tap(find.text('CPU'));
    await t.pump();
    await start();
    expect(got!.seats, [for (final p in h.players.value) p.id]);
    expect(got!.seats, hasLength(3));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
    t.view.reset();
  });
  testWidgets('lobby', (t) async {
    host(3);
    await shoot(t, '05-lobby', () => const RoomScreen());
    host(7);
    await shoot(t, '05-lobby-full', () => const RoomScreen(), on: ['small', 'phone']);
  });
  testWidgets('sheets: invite, invited, rules', (t) async {
    final h = host(2);
    Widget button(void Function(BuildContext) f) => Builder(
      builder: (c) => Scaffold(
        body: Center(child: Pill('open', onTap: () => f(c))),
      ),
    );
    Future<void> tap(WidgetTester t) => t.tap(find.text('open'));
    await shoot(t, '05-invite', () => button((c) => showInvite(c, h)), then: tap);
    await shoot(t, '05-invited', () => button((c) => showInvited(c, h.code)), then: tap);
    await shoot(t, '04-rules', () => button((c) => showRules(c, 'bingo')), then: tap);
  });
  testWidgets('stats, settings, about', (t) async {
    await shoot(t, '06-stats-empty', () => const Home(), on: ['phone'], then: (t) => t.tap(find.byIcon(SolarIconsOutline.chart)));
    final h = host(3);
    final all = [for (final p in h.players.value) p.id];
    for (final (i, k) in ['ttt', 'doodle', 'bingo', 'rps', 'guess', 'ludo', 'doodle'].indexed) {
      final m = play(k, k == 'ttt' ? all.take(2).toList() : all, (m) => m.phase == Phase.matchEnd, seed: i);
      store.addMatch(
        MatchView(m.view(i.isEven ? h.me.id : all[1], 0)..['champs'] = i == 3 ? [] : [i > 3 || i == 1 ? h.me.id : all[1]]),
        [for (final id in m.all) h.player(id)!],
        'x',
        h.me.id,
      );
    }
    await shoot(t, '06-stats', () => const Home(), then: (t) => t.tap(find.byIcon(SolarIconsOutline.chart)));
    await shoot(t, '07-settings', () => const Home(), then: (t) => t.tap(find.byIcon(SolarIconsOutline.settings)));
    await shoot(t, '08-about', () => const AboutScreen());
    await shoot(
      t,
      '08-about-dumbo',
      () => const AboutScreen(),
      then: (t) => t.scrollUntilVisible(find.text('my Dumbo'), 120, scrollable: find.byType(Scrollable).first),
    );
    await shoot(t, '08-about-end', () => const AboutScreen(), on: ['phone'], then: (t) => t.drag(find.byType(ListView), const Offset(0, -900)));
    await shoot(
      t,
      '08-privacy',
      () => Builder(
        builder: (c) => Scaffold(
          body: Center(child: Pill('open', onTap: () => showPrivacy(c))),
        ),
      ),
      then: (t) => t.tap(find.text('open')),
    );
    await shoot(t, '03-home-played', () => const Home(), on: ['phone']);
  });
  testWidgets('just chat opens on the chat with a code to share', (t) async {
    final h = host(0)..chatFirst = true;
    currentRoom.value = h;
    await shoot(t, '09-chat-new', () => const RoomScreen(), on: ['phone'], then: (t) async => expect(find.text('Share this code'), findsOneWidget));
  });
  testWidgets('the call shows who talks, and mutes one or all', (t) async {
    final h = host(4), talk = Talk(h);
    final [a, k, m, z] = friends.take(4).map((p) => p.id).toList();
    talk
      ..live.addAll([a, k, m])
      ..hearing.addAll([a, k])
      ..silent.add(k)
      ..open.value = true
      ..levels.value = {a: .7};
    await shoot(
      t,
      '09-call',
      () => Scaffold(body: Center(child: VoicePanel(h, talk))),
      then: (t) async {
        expect(find.bySemanticsLabel('Speaking'), findsOneWidget);
        expect(find.text('Listen'), findsOneWidget, reason: 'nobody is heard without a yes');
        await t.tap(find.bySemanticsLabel('Mute ${friends[0].name}'));
        await t.pump();
        expect(talk.muted, {a});
        expect(talk.hearing, {a, k}, reason: 'muting keeps the line open');
        await t.tap(find.text('Mute all'));
        await t.pump();
        expect(talk.muted, {a, k});
        await t.tap(find.text('Hear all'));
        await t.pump();
        expect(talk.muted, isEmpty);
      },
    );
    expect(z, isNotEmpty);
    await talk.leave();
    expect((talk.joined, talk.open.value), (false, false));
    talk.dispose();
  });
  testWidgets('rooms are kept', (t) async {
    final a = friends[0], b = friends[1];
    store
      ..keepRoom(SavedRoom('K7M29QXA', '1', DateTime.now().subtract(const Duration(days: 1)), const [], ''))
      ..keepRoom(SavedRoom('B4C5D6E7', '2', DateTime.now(), [a, b], 'Rematch at nine?'));
    expect([for (final r in store.rooms) r.code], ['B4C5D6E7', 'K7M29QXA']);
    expect(store.rooms.first.people.map((p) => p.name), [a.name, b.name]);
    await shoot(t, '03-home-rooms', () => const Home());
    await shoot(t, '09-rooms', () => const Home(), then: (t) => t.tap(find.bySemanticsLabel('Chat with friends')));
    store.dropRoom(store.rooms.last);
    expect([for (final r in store.rooms) r.code], ['B4C5D6E7']);

    store.dropRoom(store.rooms.first);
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
  testWidgets('a sticker flies over the screen and is not left unread', (t) async {
    final h = host(3);
    // Another test may have left the chat open.
    chatOpen = false;
    await shoot(
      t,
      '09-sticker',
      () => const RoomScreen(),
      then: (t) async {
        h.chat.put(ChatMsg(randomId(), friends[1].id, 'sticker', 9, at: 1766800000000, seq: 1));
        await t.pump();
        for (var i = 0; i < 9; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(Flow), findsOneWidget);
        expect(h.chat.unread, 0);
      },
    );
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
