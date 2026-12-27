// Draws every icon and banner with the app's own painters, so brand and app
// never drift apart. Run after `flutter test`, which leaves screenshots in build/shots.
//   flutter test tool/make_brand.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/ui/art.dart';
import 'package:toli/ui/buddy.dart';
import 'package:toli/ui/theme.dart';

import '../test/stage.dart' show loadFonts;

Future<void> save(String path, int w, int h, void Function(Canvas c, Size s) paint) async {
  final r = ui.PictureRecorder();
  paint(Canvas(r), Size(w.toDouble(), h.toDouble()));
  final img = await r.endRecording().toImage(w, h);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

const res = 'android/app/src/main/res';

/// The logo inside an adaptive icon: only the middle 72 of 108 is visible.
void inset(Canvas c, Size s, void Function(Canvas, Size) draw) {
  c.translate(s.width / 6, s.height / 6);
  draw(c, s * (2 / 3));
}

Widget words(String big, String small, {double size = 100, CrossAxisAlignment at = CrossAxisAlignment.start}) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: at,
  children: [
    Text(big, textAlign: at == CrossAxisAlignment.center ? TextAlign.center : TextAlign.left, style: T.display(size, height: 1.0)),
    SizedBox(height: size * .16),
    Text(small, textAlign: at == CrossAxisAlignment.center ? TextAlign.center : TextAlign.left, style: T.body(size * .32, weight: 600, height: 1.25)),
  ],
);

Widget logo(double size) => ClipRect(
  child: CustomPaint(size: Size.square(size), painter: LogoPainter(ground: false)),
);

class Phone extends StatelessWidget {
  const Phone(this.shot, this.width, {super.key});
  final ui.Image shot;
  final double width;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: width * shot.height / shot.width,
    decoration: BoxDecoration(
      color: C.ink,
      borderRadius: BorderRadius.circular(width * .13),
      border: Border.all(color: C.ink, width: width * .025),
      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 60, offset: Offset(0, 30))],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(width * .108),
      child: RawImage(image: shot, fit: BoxFit.cover, filterQuality: FilterQuality.high),
    ),
  );
}

void main() {
  setUpAll(loadFonts);

  test('icons', () async {
    await save('assets/brand/icon.png', 512, 512, (c, s) => LogoPainter().paint(c, s));
    for (final (d, k) in [('mdpi', 1.0), ('hdpi', 1.5), ('xhdpi', 2.0), ('xxhdpi', 3.0), ('xxxhdpi', 4.0)]) {
      final n = (108 * k).round();
      await save('$res/mipmap-$d/ic_launcher_foreground.png', n, n, (c, s) => inset(c, s, LogoPainter(ground: false).paint));
      await save('$res/mipmap-$d/ic_launcher_monochrome.png', n, n, (c, s) {
        c.saveLayer(Offset.zero & s, Paint());
        inset(c, s, (c, s) {
          c.scale(s.width / 100);
          for (final (x, top, w, eye) in [(68.0, 24.0, 40.0, 7.4), (32.0, 37.0, 38.0, 7.0), (56.0, 58.0, 42.0, 7.8)]) {
            final r = RRect.fromRectAndRadius(Rect.fromLTWH(x - w / 2, top, w, 110), Radius.circular(w / 2));
            c.drawRRect(r.inflate(2.6), Paint()..blendMode = BlendMode.clear);
            c.drawRRect(r, Paint()..color = const Color(0xFFFFFFFF));
            for (final k in [-1, 1]) {
              c.drawOval(
                Rect.fromCenter(center: Offset(x + k * eye * 1.15, top + w * .5), width: eye * 1.5, height: eye * 1.8),
                Paint()..blendMode = BlendMode.clear,
              );
            }
          }
        });
        c.restore();
      });
      final l = (48 * k).round();
      await save('$res/mipmap-$d/ic_launcher.png', l, l, (c, s) {
        c.clipRSuperellipse(RSuperellipse.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * .24)));
        LogoPainter().paint(c, s);
      });
    }
  });

  testWidgets('banners', (t) async {
    debugDisableShadows = false;
    final shots = <String, ui.Image>{};
    await t.runAsync(() async {
      for (final n in ['03-home', '05-lobby', '09-chat', '11-ttt', '12-bingo', '13-guess', '14-rps-show', '15-doodle-vote-2', '16-end']) {
        final codec = await ui.instantiateImageCodec(File('build/shots/hero/$n.png').readAsBytesSync());
        shots[n] = (await codec.getNextFrame()).image;
      }
    });

    Future<void> board(String path, double w, double h, Color bg, List<Widget> kids) async {
      final key = GlobalKey();
      t.view
        ..physicalSize = Size(w, h)
        ..devicePixelRatio = 1;
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme(),
            home: Material(
              color: bg,
              child: ClipRect(
                child: Stack(clipBehavior: Clip.none, children: kids),
              ),
            ),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull, reason: path);
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        File(path)
          ..createSync(recursive: true)
          ..writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    Widget phone(String n, double w) => Phone(shots[n]!, w);

    // Wide banners: name on the left, two real screens on the right.
    for (final (path, w, h) in [
      ('docs/media/banner.png', 1280.0, 640.0),
      ('launch/play-feature-1024x500.png', 1024.0, 500.0),
      ('website/og.png', 1200.0, 630.0),
    ]) {
      await board(path, w, h, C.genda, [
        Positioned(
          left: w * .065,
          top: h * .14,
          child: words('toli', 'Your gang. Your games.\nNo server in the middle.', size: h * .29),
        ),
        Positioned(
          left: w * .035,
          bottom: 0,
          child: ClipRect(
            child: Align(alignment: Alignment.topCenter, heightFactor: .62, child: logo(h * .46)),
          ),
        ),
        Positioned(left: w * .53, top: h * .14, child: phone('15-doodle-vote-2', w * .205)),
        Positioned(left: w * .76, top: h * .26, child: phone('12-bingo', w * .205)),
      ]);
    }

    // Square and story posts.
    await board('launch/post-square-1080.png', 1080, 1080, C.rani, [
      Positioned(left: 70, top: 76, child: words('Friends,\nnot servers.', 'Five party games between your phones.', size: 118)),
      Positioned(left: 190, top: 500, child: phone('12-bingo', 330)),
      Positioned(left: 560, top: 580, child: phone('05-lobby', 330)),
    ]);
    await board('launch/post-square-challenge-1080.png', 1080, 1080, C.mirch, [
      const Positioned(left: 60, top: 350, child: GameArt('stone', size: 330)),
      const Positioned(left: 375, top: 350, child: GameArt('paper', size: 330)),
      const Positioned(left: 690, top: 350, child: GameArt('scissors', size: 330)),
      Positioned(left: 0, right: 0, top: 110, child: words('Settle it.', 'Stone paper scissors, best of five.', size: 140, at: CrossAxisAlignment.center)),
      Positioned(
        left: 0,
        right: 0,
        bottom: 90,
        child: Text('toli', textAlign: TextAlign.center, style: T.display(120)),
      ),
    ]);
    await board('launch/story-1080x1920.png', 1080, 1920, C.genda, [
      Positioned(left: 0, right: 0, top: 210, child: words('toli', 'Your gang. Your games.', size: 250, at: CrossAxisAlignment.center)),
      Positioned(left: 265, top: 720, child: phone('03-home', 550)),
    ]);

    // Store screenshots: one promise per screen.
    for (final (i, (shot, big, small, bg)) in [
      ('03-home', 'Your phone\nis the server', 'Open a room. Share the code. Play.', C.genda),
      ('15-doodle-vote-2', 'One word.\nEverybody draws', 'Then the room picks the best one.', C.aasman),
      ('12-bingo', 'Bingo, the\nnotebook way', 'Take turns or let it call fast.', C.rani),
      ('11-ttt', 'Three in a row.\nNo mercy', 'Against friends or the CPU.', C.mor),
      ('14-rps-show', 'Settle it\nproperly', 'Up to eight hands at once.', C.mirch),
      ('13-guess', 'Higher.\nLower. Got it', 'The range shrinks with every guess.', C.tota),
      ('09-chat', 'Trash talk,\nsealed', 'Encrypted chat, stickers and files.', C.tint(C.jamun, .45)),
    ].indexed) {
      await board('launch/play-screens/${i + 1}-$shot.png', 1080, 1920, bg, [
        Positioned(left: 0, right: 0, top: 120, child: words(big, small, size: 112, at: CrossAxisAlignment.center)),
        Positioned(left: 225, top: 560, child: phone(shot, 630)),
      ]);
    }

    // The crew, for the README and the site.
    await board('docs/media/crew.png', 1600, 330, C.paper, [
      for (final (i, (look, mood)) in const [
        ([2, 1, 0, 1, 3, 1], Mood.happy),
        ([4, 6, 1, 0, 0, 0], Mood.idle),
        ([1, 3, 0, 0, 4, 3], Mood.wink),
        ([0, 4, 0, 0, 5, 2], Mood.cheer),
        ([3, 5, 3, 1, 7, 4], Mood.idle),
        ([5, 0, 0, 4, 6, 5], Mood.love),
        ([0, 7, 2, 2, 1, 0], Mood.think),
      ].indexed)
        Positioned(
          left: 28 + i * 222,
          top: i.isEven ? 30 : 60,
          child: Buddy(look, size: 220, mood: mood, alive: false, gaze: Offset((i - 3) * -.2, .2)),
        ),
    ]);
    debugDisableShadows = true;
  });
}
