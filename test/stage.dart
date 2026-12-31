import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/core/app.dart';
import 'package:toli/core/store.dart';
import 'package:toli/games/doodle.dart';
import 'package:toli/games/game.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/buddy.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/theme.dart';

/// A room frozen in one moment, for looking at screens.
class StageHost extends HostRoom {
  StageHost(super.me, super.files);
  void put({List<Player>? people, Match? m, String? as, Net on = Net.live, String roomCode = 'K7M29QXA'}) {
    code = roomCode;
    net.value = on;
    if (people != null) players.value = [me, ...people];
    if (m != null) {
      if (m.phase != Phase.intro) {
        if (m.game case Doodle(:final gallery)) {
          for (final e in gallery.entries) {
            art['${m.id}/${m.round}/${e.key}'] = e.value;
          }
        }
      }
      match.value = MatchView(jsonDecode(jsonEncode(m.view(me.id, 0))) as Json);
    }
  }
}

final friends = [
  Player(randomId(), 'Asha', [11, 2, 0, 1, 0]),
  Player(randomId(), 'Kabir', [1, 3, 1, 0, 0]),
  Player(randomId(), 'Meera', [13, 4, 0, 4, 0]),
  Player(randomId(), 'Wwwwwwwwwwwwww', [2, 5, 3, 2, 0]),
  Player(randomId(), 'Zoya', [4, 1, 0, 1, 7]),
  Player(randomId(), 'Dev', [12, 6, 0, 2, 0]),
  Player(randomId(), 'Ira', [5, 4, 4, 3, 6]),
];

/// Runs a real match with seeded luck until [stop] says it looks right.
Match play(String kind, List<String> seats, bool Function(Match) stop, {int bestOf = 3, Json opts = const {}, int seed = 4, Set<String> humans = const {}}) {
  final m = Match(
    id: 'stage',
    kind: kind,
    bestOf: bestOf,
    opts: {...opts},
    seats: seats,
    bots: {
      for (final s in seats)
        if (!humans.contains(s)) s: 2,
    },
    rng: Random(seed),
  )..begin(0);
  for (var i = 0; i < 5000 && !stop(m); i++) {
    m.wake(m.wakeAt!);
  }
  return m;
}

Future<void> loadFonts() async {
  Future<void> f(String name, String path) => (FontLoader(name)..addFont(File(path).readAsBytes().then((b) => b.buffer.asByteData()))).load();
  await f('Anek', 'assets/fonts/AnekLatin.ttf');
  final config = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map;
  final root = Uri.parse((config['packages'] as List).firstWhere((p) => (p as Map)['name'] == 'solar_icons')['rootUri'] as String).toFilePath();
  await f('packages/solar_icons/SolarIcons', '$root/fonts/SolarIcons.ttf');
}

const phones = {'small': Size(320, 568), 'phone': Size(393, 852), 'tablet': Size(800, 1180)};

/// `--dart-define=HERO=true` also saves sharp pictures for tool/make_brand.dart.
const hero = bool.fromEnvironment('HERO');

Future<void> loadArt() => Future.wait([for (final f in Directory('assets/cast').listSync()) Art.load(f.uri.pathSegments.last.replaceAll('.webp', ''))]);

Future<void> openStore() async {
  store = Store(Directory.systemTemp.createTempSync('toli_stage_'), {});
  store.saveProfile('Deepak', [10, 3, 0, 1, 0]);
}

/// Pumps a screen on each phone, fails on overflow, and saves a picture.
Future<void> shoot(
  WidgetTester t,
  String name,
  Widget Function() build, {
  Future<void> Function(WidgetTester)? then,
  Iterable<String>? on,
  int ms = 1600,
}) async {
  debugDisableShadows = !hero;
  await t.runAsync(loadArt);
  for (final p in on ?? phones.keys) {
    final key = GlobalKey();
    t.view
      ..physicalSize = phones[p]! * 2
      ..devicePixelRatio = 2
      ..padding = const FakeViewPadding(top: 60, bottom: 40);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          key: UniqueKey(),
          debugShowCheckedModeBanner: false,
          theme: theme(),
          builder: (c, w) => MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.25,
            child: Snug(child: Toaster(child: w!)),
          ),
          home: build(),
        ),
      ),
    );
    for (var i = 0; i < ms / 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    if (then != null) {
      await then(t);
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate().toList()) {
        final image = (e.widget as Image).image;
        // Tests have no internet.
        if (image is! NetworkImage) await precacheImage(image, e);
      }
    });
    await t.pump();
    expect(t.takeException(), isNull, reason: '$name on $p');
    if (hero && p != 'phone') continue;
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: hero ? 2.4 : 1.5);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('build/shots/${hero ? 'hero' : p}/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }
  debugDisableShadows = true;
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 8));
  t.view.reset();
}

FileHub stageFiles() => FileHub(Directory.systemTemp.createTempSync('toli_stage_'));

/// A picture of what is on screen right now.
Future<void> snap(WidgetTester t, GlobalKey key, String name) => t.runAsync(() async {
  final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  File('build/shots/phone/$name.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
});
