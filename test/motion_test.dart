import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/ui/buddy.dart';

import 'stage.dart';

/// Frames of the elephant's ear flap, to check the motion by eye, and a cost check.
void main() {
  setUpAll(() async {
    await loadFonts();
    await openStore();
  });

  testWidgets('elephant flaps', (t) async {
    await t.runAsync(loadArt);
    Widget frame(double k) => CustomPaint(
      size: const Size.square(190),
      painter: BuddyPainter(
        const [dumbo, 3, 0, 1, 0],
        Mood.idle,
        images: [Art.of('b83')],
        sway: sin(k * pi * 2) * (1 - k),
        flap: pow(sin(k * pi * 3), 2),
        disc: false,
      ),
    );
    await shoot(
      t,
      '00-dumbo',
      on: ['tablet'],
      () => Scaffold(
        body: Wrap(
          children: [
            for (final k in [0.0, .08, .17, .25, .4, .5, .7, .85]) frame(k),
            for (final m in [Mood.happy, Mood.love, Mood.shock, Mood.sleep]) Buddy(const [dumbo, 4, 0, 0, 0], size: 190, mood: m, alive: false),
            for (final k in [5, 2, 6, 7]) Buddy([dumbo, k, k % 7, 0, k], size: 190, alive: false),
          ],
        ),
      ),
    );
  });

  test('a moving character costs well under a millisecond to record', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final r = ui.PictureRecorder();
    Canvas(r).drawColor(const Color(0xFFFFFFFF), BlendMode.src);
    final img = await r.endRecording().toImage(460, 460);
    final sw = Stopwatch()..start();
    for (var i = 0; i < 400; i++) {
      final rec = ui.PictureRecorder();
      BuddyPainter(const [dumbo, 3, 0, 1, 0], Mood.idle, images: [img], sway: .5, flap: .5).paint(Canvas(rec), const Size.square(200));
      rec.endRecording().dispose();
    }
    expect(sw.elapsedMilliseconds / 400, lessThan(1));
  });
}
