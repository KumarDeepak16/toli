// Plays three short scenes and saves every frame for the README animation.
//   flutter test tool/make_demo.dart
//   ffmpeg -framerate 16 -i build/demo/%03d.png -c:v libwebp_anim -loop 0 -q:v 70 docs/media/demo.webp
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/core/app.dart';
import 'package:toli/games/game.dart';
import 'package:toli/games/ludo.dart';
import 'package:toli/games/rps.dart';
import 'package:toli/ui/room_screen.dart';
import 'package:toli/ui/splash.dart';
import 'package:toli/ui/theme.dart';

import '../test/stage.dart';

const frames = 112, step = Duration(microseconds: 62500);

void main() {
  setUpAll(() async {
    await loadFonts();
    await openStore();
  });

  /// One scene as pictures. [beat] is called before each frame.
  Future<List<ui.Image>> film(WidgetTester t, Widget Function() scene, void Function(int i) beat) async {
    debugDisableShadows = false;
    await t.runAsync(loadArt);
    final key = GlobalKey(), out = <ui.Image>[];
    t.view
      ..physicalSize = const Size(780, 1680)
      ..devicePixelRatio = 2
      ..padding = const FakeViewPadding(top: 60, bottom: 40);
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(key: UniqueKey(), debugShowCheckedModeBanner: false, theme: theme(), home: scene()),
      ),
    );
    for (var i = 0; i < frames; i++) {
      beat(i);
      await t.pump(step);
      await t.runAsync(() async => out.add(await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: .74)));
    }
    debugDisableShadows = true;
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
    return out;
  }

  StageHost table(String kind, int people, bool Function(Match) start, void Function(Match Function()) ready) {
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(people).toList());
    currentRoom.value = h;
    final m = play(kind, [for (final p in h.players.value) p.id], start);
    h.put(m: m);
    ready(() {
      m.wake(m.wakeAt!);
      h.put(m: m);
      return m;
    });
    return h;
  }

  testWidgets('demo', (t) async {
    final scenes = <List<ui.Image>>[await film(t, () => const Splash(), (_) {})];
    late Match Function() next;

    table('ludo', 3, (m) => m.phase == Phase.play && (m.game as Ludo).at.values.expand((p) => p).where((p) => p > 0).length > 4, (n) => next = n);
    scenes.add(await film(t, () => const RoomScreen(), (i) => i > 4 && i % 14 == 0 ? next() : null));

    table('rps', 1, (m) => m.phase == Phase.play && !(m.game as Rps).show, (n) => next = n);
    scenes.add(
      await film(t, () => const RoomScreen(), (i) {
        if (i != 20 && i != 84) return;
        for (var k = 0; k < 9; k++) {
          final m = next();
          if (m.game case final Rps g when g.show == (i == 20)) break;
        }
      }),
    );

    await t.runAsync(() async {
      for (var i = 0; i < frames; i++) {
        final r = ui.PictureRecorder(), c = Canvas(r), a = scenes.first.first, w = a.width + 0.0, h = a.height + 0.0;
        for (final (k, s) in scenes.indexed) {
          final box = RRect.fromRectAndRadius(Rect.fromLTWH(12 + k * (w + 36), 12, w, h), const Radius.circular(34));
          c
            ..drawRRect(box.inflate(6), Paint()..color = C.ink)
            ..save()
            ..clipRRect(box)
            ..drawImage(s[i], box.outerRect.topLeft, Paint())
            ..restore();
        }
        final img = await r.endRecording().toImage((w * 3 + 96).round(), (h + 24).round());
        File('build/demo/${'$i'.padLeft(3, '0')}.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      }
    });
  });
}
