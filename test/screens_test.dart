import 'dart:io';
import 'dart:ui' show instantiateImageCodec;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:toli/core/app.dart';
import 'package:toli/core/songs.dart';
import 'package:toli/core/store.dart';
import 'package:toli/games/game.dart';
import 'package:toli/main.dart';
import 'package:toli/net/bell.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/about.dart';
import 'package:toli/ui/chat.dart';
import 'package:toli/ui/home.dart';
import 'package:toli/ui/invite.dart';
import 'package:toli/ui/rules.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/player_card.dart';
import 'package:toli/ui/profile.dart';
import 'package:toli/ui/room_screen.dart';
import 'package:toli/ui/rooms.dart';
import 'package:toli/ui/buddy.dart';
import 'package:toli/ui/call.dart';
import 'package:toli/ui/setup.dart';
import 'package:toli/ui/splash.dart';
import 'package:toli/ui/story.dart';

import 'package:toli/net/talk.dart';

import 'package:toli/ui/theme.dart';
import 'package:toli/ui/tube.dart';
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
  testWidgets('a reserved name needs something added, and who has it keeps it', (t) async {
    final was = store.profile!;
    addTearDown(() => store.saveProfile(was.name, was.look));
    await shoot(
      t,
      '02-profile-reserved',
      () => const ProfileEdit(),
      on: ['phone', 'small'],
      then: (t) async {
        // Deepak has the name already, from before it was reserved.
        store.saveProfile('Deepak', was.look);
        await t.enterText(find.byType(TextField), 'deepak');
        await t.pump();
        expect(find.textContaining('specially reserved'), findsNothing);
        await t.enterText(find.byType(TextField), 'vivek###');
        await t.pump();
        expect(find.textContaining('specially reserved'), findsNothing, reason: 'the way in for its owner');
        await t.enterText(find.byType(TextField), 'vivek');
        await t.pump();
        expect(find.textContaining('vivek is a specially reserved'), findsOneWidget);
        await t.ensureVisible(find.text('vivek01'));
        await t.tap(find.text('vivek01'));
        await t.pump();
        expect(find.textContaining('a specially reserved'), findsNothing);
        await t.enterText(find.byType(TextField), 'vivek');
        await t.pump();
        expect(find.textContaining('vivek is a specially reserved'), findsOneWidget);
        await t.ensureVisible(find.text('Save'));
        await t.tap(find.text('Save'));
        await t.pump();
        expect(store.profile!.name, 'Deepak');
      },
    );
  });
  testWidgets('### gives a reserved name to its owner, without the signs', (t) async {
    final was = store.profile!;
    addTearDown(() => store.saveProfile(was.name, was.look));
    await shoot(
      t,
      '02-profile-owner',
      () => Builder(builder: (c) => Pill('edit', onTap: () => Navigator.push(c, screen<void>(const ProfileEdit())))),
      on: ['phone'],
      then: (t) async {
        await t.tap(find.text('edit'));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        await t.enterText(find.byType(TextField), 'Vivek###');
        await t.pump();
        await t.tap(find.text('Save'));
        await t.pump();
        expect(store.profile!.name, 'Vivek');
      },
    );
  });
  testWidgets('online: connecting, nobody, people, hidden, and a swipe away', (t) async {
    addTearDown(() {
      Reach.online.value = (const [], false);
      store.setFlag('seen', true);
    });
    Future<void> open(WidgetTester t) async {
      await t.tap(find.byIcon(SolarIconsOutline.usersGroupRounded));
      await t.pump(const Duration(milliseconds: 400));
    }

    await shoot(
      t,
      '08-online-wait',
      () => const Home(),
      on: ['phone'],
      then: (t) async {
        await open(t);
        expect(find.text('Connecting'), findsOneWidget);
      },
    );
    Reach.online.value = (const [], true);
    await shoot(t, '08-online-none', () => const Home(), on: ['phone', 'small'], then: open);
    Reach.online.value = ([for (final (i, p) in friends.indexed) (who: p..no = '123456789$i', busy: i > 4, half: '')], true);
    await shoot(
      t,
      '08-online',
      () => const Home(),
      then: (t) async {
        // The first swipe to the left leads here.
        expect(find.text('7'), findsOneWidget);
        await t.fling(find.byType(Home), const Offset(-250, 0), 1200);
        await t.pump(const Duration(milliseconds: 400));
        expect(find.text('7 other phones have Toli open'), findsOneWidget);
        expect(find.text('Asha #90'), findsOneWidget);
      },
    );
    store.setFlag('seen', false);
    Reach.online.value = (const [], false);
    await shoot(t, '08-online-hidden', () => const Home(), on: ['phone'], then: open);
    for (final p in friends) {
      p.no = null;
    }
  });
  testWidgets('being asked to play opens from below, with a yes, a no, and a swipe away', (t) async {
    final got = <bool?>[];
    for (var i = 0; i < 1; i++) {
      await shoot(
        t,
        '09-call-$i',
        () => Builder(
          builder: (c) => Scaffold(
            body: Center(child: Pill('ring', onTap: () async => got.add(await showCall(c, friends[i == 0 ? 3 : 0], (_) {})))),
          ),
        ),
        on: i == 0 ? ['small', 'phone'] : ['phone'],
        then: (t) async {
          await t.tap(find.text('ring'));
          for (var k = 0; k < 6; k++) {
            await t.pump(const Duration(milliseconds: 100));
          }
          expect(find.textContaining('from the Adda'), findsOneWidget);
        },
      );
    }
    for (final (end, says) in [('Join', true), ('No', false), (null, null)]) {
      got.clear();
      Route<Object?>? open;
      await t.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: theme(),
          home: Builder(
            builder: (c) => Scaffold(
              body: Center(child: Pill('ring', onTap: () async => got.add(await showCall(c, friends[0], (r) => open = r)))),
            ),
          ),
        ),
      );
      await t.tap(find.text('ring'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      // The caller gave up: the sheet goes by itself.
      end == null ? open!.navigator!.removeRoute(open!) : await t.tap(find.text(end));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(got, [says]);
      expect(find.textContaining('from the Adda'), findsNothing);
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });
  testWidgets('a song for everyone starts from the headphones', (t) async {
    late StageHost h;
    for (final on in [false, true]) {
      await shoot(
        t,
        '09-song-${on ? 'on' : 'pick'}',
        () {
          h = host(1);
          return const RoomScreen();
        },
        on: ['phone', 'small'],
        then: (t) async {
          if (on) {
            for (final (i, n) in ['Tum Hi Ho', 'Kesariya, the long version from the film with everything in it', 'Apna Bana Le'].indexed) {
              h.chat.put(ChatMsg('$i' * 32, i == 1 ? h.me.id : friends[0].id, 'file', FileMeta('$i' * 32, '$n.m4a', 9, 'audio/mp4').toJson(), seq: i + 1));
            }
            Songs.now!.song.value = Song((id: '0' * 32, ms: 262000), on: true, at: 83000, next: [(id: '1' * 32, ms: 268000), (id: '2' * 32, ms: 304000)]);
          }
          await t.pump();
          await t.tap(find.byIcon(SolarIconsBold.headphonesRound));
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
          expect(find.text(on ? 'Up next' : 'From this phone'), findsOneWidget);
        },
      );
    }
  });
  testWidgets('YouTube plays small beside the dock, can be moved, and grows into the sheet', (t) async {
    late StageHost h;
    await shoot(
      t,
      '09-song-tube',
      () {
        h = host(1);
        return const RoomScreen();
      },
      on: ['phone', 'small'],
      then: (t) async {
        expect(find.byIcon(SolarIconsBold.skipNext), findsNothing);
        Songs.now!
          ..addTube('dQw4w9WgXcQ')
          ..addTube('kJQP7kiw5Fk')
          ..addTube('PLFgquLnL59alCl_2TQvOiD5Vgm1hCaGSI');
        await t.pump();
        // Small beside the dock, and out of the way when it is dragged.
        final small = find.descendant(of: find.byType(TubePlayer), matching: find.bySemanticsLabel('The song everyone hears')), at = t.getCenter(small);
        expect(t.getSize(small).width, lessThan(60));
        await t.drag(small, const Offset(-60, -90));
        await t.pump();
        expect(t.getCenter(small), isNot(at));
        await t.tap(small);
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        await t.tap(find.byIcon(SolarIconsBold.skipNext));
        await t.pump();
        expect(Songs.now!.song.value!.id, 'kJQP7kiw5Fk');
        expect(tubeWide.value, isTrue, reason: 'it stays open for the next one');
        expect(currentRoom.value, h);
      },
    );
  });
  testWidgets('a call shows how it goes', (t) async {
    addTearDown(() => ringing.value = const {});
    host(0).put(people: []);
    for (final (i, (text, on)) in [('It rings. Waiting for a yes', true), ('Cannot play right now', false)].indexed) {
      await shoot(
        t,
        '09-ringing-$i',
        () => const RoomScreen(),
        on: ['phone', 'small'],
        then: (t) async {
          ringing.value = {'1': (who: friends[0], text: text, on: on), '2': (who: friends[2], text: 'Ringing at their phone', on: true)};
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
          expect(find.text(text), findsOneWidget);
        },
      );
    }
  });
  testWidgets('more people from Online can be asked from inside the room', (t) async {
    final h = host(1);
    addTearDown(() {
      ringing.value = const {};
      Reach.online.value = (const [], false);
      h.passing = false;
    });
    Reach.online.value = ([for (final (i, p) in friends.take(4).indexed) (who: Player(p.id, p.name, p.look, no: '123456789$i'), busy: i > 2, half: '')], true);
    for (final passing in [true, false]) {
      h.passing = passing;
      await shoot(
        t,
        '09-ask-${passing ? 'open' : 'friends'}',
        () => const RoomScreen(),
        on: ['phone', 'small'],
        then: (t) async {
          final tile = find.byIcon(SolarIconsOutline.usersGroupRounded);
          await t.ensureVisible(tile);
          await t.tap(tile);
          await t.pump();
          await t.pump(const Duration(milliseconds: 500));
          // A room for friends asks first.
          expect(find.text('Let people from the Adda in?'), passing ? findsNothing : findsOneWidget);
          expect(find.text('Ask from the Adda'), passing ? findsOneWidget : findsNothing);
          if (!passing) return;
          expect(find.text('Play'), findsNWidgets(3));
          ringing.value = {'1234567890': (who: friends[0], text: 'It rings. Waiting for a yes', on: true)};
          await t.pump();
          expect(find.text('Play'), findsNWidgets(2), reason: 'the others can still be asked');
        },
      );
      ringing.value = const {};
    }
  });
  testWidgets('profile: the boss', (t) async {
    final was = store.profile!;
    store.saveProfile(was.name, [boss, 4, 0, 6, 0]);
    addTearDown(() => store.saveProfile(was.name, was.look));
    await shoot(t, '02-profile-boss', () => const ProfileEdit(), on: ['phone']);
    await shoot(t, '03-home-boss', () => const Home(), on: ['phone']);
  });
  testWidgets('profile: someone of your own', (t) async {
    final was = store.profile!;
    store.saveProfile(was.name, [9, 2, 0, 1, 0, 5, 3, 0, 3, 3, 1, 2, 0]);
    addTearDown(() => store.saveProfile(was.name, was.look));
    await shoot(
      t,
      '02-profile-own',
      () => const ProfileEdit(),
      then: (t) async {
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.text('Hair'));
      },
    );
  });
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
  testWidgets('home', (t) async {
    final real = hourNow;
    addTearDown(() => hourNow = real);
    for (final (name, hour) in [('morning', 8), ('evening', 18), ('night', 23)]) {
      hourNow = () => hour;
      await shoot(t, '03-home-$name', () => const Home(), on: ['phone']);
    }
    hourNow = () => 13;
    await shoot(t, '03-home', () => const Home());
  });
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
  testWidgets('each game asks only what it needs, and CPUs can be added to a room', (t) async {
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
    expect(find.text('Best of'), findsNothing, reason: 'one Ludo is long enough');
    await start();
    expect((got!.cpus, got!.level, got!.bestOf), (3, 1, 1), reason: 'a full board, medium');
    await open(SetupSheet(ludo, solo: true));
    await t.tap(find.text('2'));
    await t.tap(find.text('Hard'));
    await t.pump();
    await start();
    expect((got!.cpus, got!.level), (1, 2));

    await open(SetupSheet(games.firstWhere((g) => g.kind == 'ttt'), solo: true));
    expect(find.text('Players'), findsNothing, reason: 'always two');
    expect(find.text('Best of'), findsOneWidget);
    await start();
    expect((got!.cpus, got!.bestOf), (1, 3));

    await open(SetupSheet(games.firstWhere((g) => g.kind == 'tower'), solo: true));
    expect(find.text('CPU'), findsNothing, reason: 'alone, nobody to choose');
    await start();
    expect((got!.cpus, got!.opts['secs']), (0, 0));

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
    for (final (i, k) in ['ttt', 'doodle', 'bingo', 'rps', 'snakes', 'ludo', 'doodle'].indexed) {
      final m = play(k, k == 'ttt' ? all.take(2).toList() : all, (m) => m.phase == Phase.matchEnd, seed: i);
      store.addMatch(
        MatchView(m.view(i.isEven ? h.me.id : all[1], 0)..['champs'] = i == 3 ? [] : [i > 3 || i == 1 ? h.me.id : all[1]]),
        [for (final id in m.all) h.player(id)!],
        'x',
        h.me.id,
      );
    }
    await shoot(t, '06-stats', () => const Home(), then: (t) => t.tap(find.byIcon(SolarIconsOutline.chart)));
    // Matches of games that have left the app are still in the past.
    for (final (i, k) in ['ulta', '2048', 'something'].indexed) {
      final m = play('rps', all.take(2).toList(), (m) => m.phase == Phase.matchEnd, seed: i);
      store.addMatch(MatchView(m.view(h.me.id, 0)..['kind'] = k), [for (final id in m.all) h.player(id)!], 'x', h.me.id);
    }
    await shoot(
      t,
      '06-stats-gone',
      () => const Home(),
      then: (t) async {
        await t.tap(find.byIcon(SolarIconsOutline.chart));
        await t.pump(const Duration(seconds: 1));
        await t.dragUntilVisible(find.text('Rewind'), find.byType(Scrollable).first, const Offset(0, -200));
        expect(find.text('2048'), findsOneWidget);
        expect(find.text('Old game'), findsOneWidget);
      },
    );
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
  testWidgets('a question that has answered itself goes away, and only that one', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Toaster(key: toastKey, child: const SizedBox.expand()),
      ),
    );
    void a(bool _) {}
    void b(bool _) {}
    bool up() => t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity).first).opacity == 1;
    toast('is live. Want to listen?', yes: 'Listen', no: 'No', onAnswer: a);
    await t.pump();
    expect(up(), isTrue);
    toastKey.currentState!.drop(b);
    await t.pump();
    expect(up(), isTrue, reason: 'another question');
    toastKey.currentState!.drop(a);
    await t.pump();
    expect(up(), isFalse);
  });
  testWidgets('who somebody is, and a picture to share', (t) async {
    host(1);
    final person = Player('x' * 32, 'Asha', friends[0].look, played: 14, won: 8, tied: 1, score: 320),
        bot = Player('y' * 32, rivals[1].name, rivals[1].look, level: 1);
    Widget button(void Function(BuildContext) f) => Builder(
      builder: (c) => Scaffold(
        body: Center(child: Pill('open', onTap: () => f(c))),
      ),
    );
    await shoot(
      t,
      '04-person',
      () => button((c) => showPlayer(c, person)),
      then: (t) async {
        await t.tap(find.text('open'));
        await t.pump(const Duration(seconds: 1));
        for (final s in ['14', '57%', '36%']) {
          expect(find.text(s), findsOneWidget);
        }
      },
    );
    await shoot(
      t,
      '04-bot',
      () => button((c) => showPlayer(c, bot)),
      then: (t) async {
        await t.tap(find.text('open'));
        await t.pump(const Duration(seconds: 1));
        expect(find.text('AI bot, medium'), findsOneWidget);
      },
    );
    final me = store.profile!;
    final Story story = (
      look: me.look,
      title: 'Wwwwwwwwwwwwww wants you in the gang',
      code: prettyNumber(me.no!),
      link: tagLink(me),
      hint: 'x',
      text: tagText(me),
    );
    final png = (await t.runAsync(() => storyPicture(story)))!;
    File('build/shots/story.png').writeAsBytesSync(png);
    final codec = (await t.runAsync(() => instantiateImageCodec(png)))!, img = (await t.runAsync(codec.getNextFrame))!.image;
    expect((img.width, img.height), (1080, 1920));
    await shoot(
      t,
      '05-story',
      () => button((c) => showStory(c, story)),
      then: (t) async {
        await t.tap(find.text('open'));
        await t.pump();
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
        await t.pump(const Duration(seconds: 1));
      },
    );
  });
  testWidgets('one room for each phone, and friends to ping', (t) async {
    final a = friends[0], b = friends[1];
    store
      ..keepRoom(SavedRoom('K7M29QXA', '1', DateTime.now().subtract(const Duration(days: 1)), const [], ''))
      ..keepRoom(SavedRoom('B4C5D6E7', '2', DateTime.now(), [a, b], 'Rematch at nine?'));
    expect([for (final r in store.rooms) r.code], ['B4C5D6E7'], reason: 'the older one is gone');
    store.meet([a, b]);
    expect(store.friends, isEmpty, reason: 'without a number nobody can be called');
    a.no = '4085551234';
    b.no = '9876543210';
    store
      ..meet([a])
      ..meet([b, Player(a.id, 'AshaNew', a.look, no: a.no)]);
    expect([for (final f in store.friends) f.name], [b.name, 'AshaNew'], reason: 'one line for each friend, with the newest name');
    expect(store.number, matches(r'^[1-9]\d{9}$'));
    expect(store.number, store.number);
    await shoot(t, '03-home-rooms', () => const Home());
    await shoot(
      t,
      '09-gang',
      () => const Home(),
      then: (t) async {
        await t.tap(find.bySemanticsLabel('Chat with friends'));
        await t.pump(const Duration(seconds: 1));
        expect(find.text('Ping'), findsNWidgets(2));
      },
    );
    a.no = b.no = null;
    store.friends.map((f) => f.id).toList().forEach(store.unfriend);
    // Nobody yet: the sheet explains itself, and a tag that is typed in becomes a friend.
    await shoot(
      t,
      '09-gang-new',
      () => const Home(),
      then: (t) async {
        store.friends.map((f) => f.id).toList().forEach(store.unfriend);
        await t.tap(find.bySemanticsLabel('Chat with friends'));
        await t.pump(const Duration(seconds: 1));
        expect(find.text('Send your link. They tap it'), findsOneWidget);
        expect(find.text('Ping'), findsNothing);
      },
    );
    await shoot(
      t,
      '09-gang-added',
      () => const Home(),
      on: ['phone'],
      then: (t) async {
        await t.tap(find.bySemanticsLabel('Chat with friends'));
        await t.pump(const Duration(seconds: 1));
        await t.enterText(find.byType(TextField), 'Asha wants you in\nhttps://toli.1619.in/#tag=4085551234&n=Asha&l=2-1-0-1-3');
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.bySemanticsLabel('Add friend'));
        await t.pump(const Duration(milliseconds: 300));
        expect((store.friends.single.no, store.friends.single.name), ('4085551234', 'Asha'));
        expect(store.owed, ['4085551234'], reason: 'her phone has not heard yet');
        expect(find.text('Ping'), findsOneWidget);
      },
    );
    store.friends.map((f) => f.id).toList().forEach(store.unfriend);
  });
  testWidgets('the host takes someone out with the cross', (t) async {
    final h = host(2);
    await shoot(
      t,
      '05-kick',
      () => const RoomScreen(),
      on: ['phone'],
      then: (t) async {
        await t.tap(find.bySemanticsLabel('Remove ${friends[0].name}'));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.text('Remove'));
        await t.pump(const Duration(seconds: 1));
      },
    );
    expect(h.players.value.map((p) => p.name), isNot(contains(friends[0].name)));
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
