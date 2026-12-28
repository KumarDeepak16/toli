// Draws every icon and banner with the app's own painters, so brand and app
// never drift apart. Run after `flutter test`, which leaves screenshots in build/shots.
//   flutter test tool/make_brand.dart
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/ui/art.dart';
import 'package:toli/ui/buddy.dart';
import 'package:toli/ui/theme.dart';

import '../test/stage.dart' show loadArt, loadFonts;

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

/// The icon is flat: plain shapes, plain colours, one idea. Three friends in a hug.
void ground(Canvas c, Size s) => c
  ..drawRect(Offset.zero & s, Paint()..color = const Color(0xFF191824))
  ..drawCircle(Offset(s.width * .5, s.height * 1.02), s.width * .62, Paint()..color = const Color(0xFF2B2940));

void friends(Canvas c, Size s, {bool mono = false}) => TrioPainter(mono: mono).paint(c, s);

const yellow = Color(0xFFFFB92E), pink = Color(0xFFFF5E9A), blue = Color(0xFF4A86FF);
Paint fill(Color c) => Paint()..color = c;

/// Two glossy oval eyes and a smile.
void drawFace(Canvas c, Offset o, double k, {Color color = BuddyPainter.ink, bool smile = true, double gap = 7.2, bool happy = false}) {
  for (final d in [-1.0, 1.0]) {
    final e = Rect.fromCenter(center: o + Offset(d * gap * k, 0), width: 5.4 * k, height: 8 * k);
    if (happy) {
      c.drawArc(Rect.fromCenter(center: e.center + Offset(0, k), width: 7 * k, height: 7 * k), pi + .3, pi - .6, false, BuddyPainter.line(2.1 * k, color));
      continue;
    }
    c
      ..drawOval(e, fill(color))
      ..drawCircle(e.center + Offset(-.7 * k, -1.8 * k), 1.35 * k, fill(C.paper));
  }
  if (smile) c.drawArc(Rect.fromCenter(center: o + Offset(0, 4.6 * k), width: 9.4 * k, height: 7.6 * k), .3, pi - .6, false, BuddyPainter.line(2.1 * k, color));
}

/// The mark: three friends in a hug. [t] 0..1 plays their entrance.
class TrioPainter extends CustomPainter {
  const TrioPainter({this.t = 1, this.mono = false});
  final double t;

  /// One colour with cut-out faces, for themed Android icons.
  final bool mono;

  @override
  void paint(Canvas c, Size size) {
    c
      ..save()
      ..scale(size.width / 100, size.height / 100);
    final hole = Paint()..blendMode = BlendMode.clear;

    void body(Offset at, double w, double h, double turn, Color color, double faceY, double k, double from) {
      final p = ((t - from) / .55).clamp(0.0, 1.0);
      if (p == 0) return;
      // Pops up from below, overshoots, settles like jelly.
      final up = 1 - Curves.easeOutBack.transform(p), wob = sin(p * pi * 3) * (1 - p) * .10;
      c
        ..save()
        ..translate(at.dx, at.dy + up * 110)
        ..rotate(turn + wob);
      c.scale(1 + wob * .6, 1 - wob * .6);
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: h), Radius.circular(w / 2));
      if (mono) c.drawRRect(r.inflate(2.2), hole);
      c.drawRRect(r, fill(mono ? C.paper : color));
      if (mono) {
        for (final d in [-1.0, 1.0]) {
          c.drawOval(Rect.fromCenter(center: Offset(d * 7.2 * k, faceY), width: 5.4 * k, height: 8 * k), hole);
        }
        c.drawArc(
          Rect.fromCenter(center: Offset(0, faceY + 4.6 * k), width: 9.4 * k, height: 7.6 * k),
          .3,
          pi - .6,
          false,
          BuddyPainter.line(2.1 * k)..blendMode = BlendMode.clear,
        );
      } else {
        drawFace(c, Offset(0, faceY), k, happy: t < 1 && p > .3 && p < .8);
      }
      c.restore();
    }

    body(const Offset(32, 58), 35, 74, -.12, pink, -19, .82, 0);
    body(const Offset(68, 54), 35, 78, .12, blue, -21, .82, .12);
    body(const Offset(50, 99), 64, 92, 0, yellow, -20, 1.25, .24);
    final hug = ((t - .66) / .2).clamp(0.0, 1.0);
    if (hug > 0) {
      for (final (x, color) in const [(26.0, pink), (74.0, blue)]) {
        final h = Rect.fromCenter(center: Offset(x, 69), width: 15 * hug, height: 12 * hug);
        if (mono) c.drawOval(h.inflate(2), hole);
        c.drawOval(h, fill(mono ? C.paper : color));
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(TrioPainter o) => o.t != t;
}

/// Only the middle 72 of an adaptive icon's 108 units is sure to be visible.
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

/// The app icon as a sticker.
Widget logo(double size) => Container(
  width: size,
  height: size,
  clipBehavior: Clip.antiAlias,
  decoration: BoxDecoration(color: const Color(0xFF191824), borderRadius: BorderRadius.circular(size * .24)),
  child: const CustomPaint(painter: TrioPainter()),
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
  setUpAll(() async {
    await loadFonts();
    await loadArt();
  });

  test('icons', () async {
    await save('assets/brand/icon.png', 512, 512, (c, s) {
      ground(c, s);
      friends(c, s);
    });
    for (final (d, k) in [('mdpi', 1.0), ('hdpi', 1.5), ('xhdpi', 2.0), ('xxhdpi', 3.0), ('xxxhdpi', 4.0)]) {
      final n = (108 * k).round();
      await save('$res/mipmap-$d/ic_launcher_foreground.png', n, n, (c, s) => inset(c, s, friends));
      await save(
        '$res/mipmap-$d/ic_launcher_background.png',
        n,
        n,
        (c, s) => inset(c, s, (c, s) {
          c.translate(-s.width * .25, -s.height * .25);
          ground(c, s * 1.5);
        }),
      );
      await save('$res/mipmap-$d/ic_launcher_monochrome.png', n, n, (c, s) {
        c.saveLayer(Offset.zero & s, Paint());
        inset(c, s, (c, s) => friends(c, s, mono: true));
        c.restore();
      });
      final l = (48 * k).round();
      await save('$res/mipmap-$d/ic_launcher.png', l, l, (c, s) {
        c.clipRSuperellipse(RSuperellipse.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * .24)));
        ground(c, s);
        friends(c, s);
      });
    }
  });

  testWidgets('banners', (t) async {
    debugDisableShadows = false;
    final shots = <String, ui.Image>{};
    await t.runAsync(() async {
      for (final n in [
        '03-home',
        '05-lobby',
        '09-chat',
        '11-ttt',
        '12-bingo',
        '13-guess',
        '14-rps-show',
        '15-doodle-vote-2',
        '16-end',
        '17-ludo',
        '18-ulta-guess',
        '02-profile',
        '06-stats',
      ]) {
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

    // Wide banners: name on the left, three real screens on the right.
    for (final (path, w, h) in [
      ('docs/media/banner.png', 1280.0, 640.0),
      ('launch/play-feature-1024x500.png', 1024.0, 500.0),
      ('website/og.png', 1200.0, 630.0),
    ]) {
      await board(path, w, h, C.sun, [
        Positioned(left: w * .06, top: h * .12, child: logo(h * .24)),
        Positioned(
          left: w * .06,
          top: h * .42,
          child: words('toli', 'Your gang.\nYour games.', size: h * .26),
        ),
        Positioned(left: w * .36, top: h * .20, child: phone('17-ludo', w * .18)),
        Positioned(left: w * .565, top: h * .10, child: phone('03-home', w * .18)),
        Positioned(left: w * .77, top: h * .20, child: phone('18-ulta-guess', w * .18)),
      ]);
    }

    // Square and story posts.
    await board('launch/post-square-1080.png', 1080, 1080, C.pink, [
      Positioned(left: 70, top: 76, child: words('Friends,\nnot servers.', 'Seven party games between your phones.', size: 118)),
      Positioned(left: 190, top: 500, child: phone('17-ludo', 330)),
      Positioned(left: 560, top: 580, child: phone('05-lobby', 330)),
    ]);
    await board('launch/post-square-challenge-1080.png', 1080, 1080, C.coral, [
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
    await board('launch/story-1080x1920.png', 1080, 1920, C.sun, [
      Positioned(left: 0, right: 0, top: 210, child: words('toli', 'Your gang. Your games.', size: 250, at: CrossAxisAlignment.center)),
      Positioned(left: 265, top: 720, child: phone('03-home', 550)),
    ]);

    // Store screenshots: one promise per screen.
    for (final (i, (shot, big, small, bg)) in [
      ('03-home', 'Your phone\nis the server', 'Open a room. Share the code. Play.', C.sun),
      ('17-ludo', 'Ludo, the\nreal rules', 'Roll, race, and send them back.', C.violet),
      ('18-ulta-guess', 'Sing it.\nIn reverse', 'Can they still name the song?', C.teal),
      ('15-doodle-vote-2', 'One word.\nEverybody draws', 'Then the room picks the best one.', C.sky),
      ('12-bingo', 'Bingo, the\nnotebook way', 'Take turns or let it call fast.', C.pink),
      ('11-ttt', 'Three in a row.\nNo mercy', 'Against friends or the CPU.', C.blue),
      ('14-rps-show', 'Settle it\nproperly', 'Up to eight hands at once.', C.coral),
      ('13-guess', 'Higher.\nLower. Got it', 'The range shrinks with every guess.', C.green),
      ('09-chat', 'Trash talk,\nsealed', 'Encrypted chat, voice, stickers and files.', C.tint(C.violet, .45)),
      ('02-profile', 'Be a cloud.\nOr a cool guy', '19 characters, thousands of looks.', C.tint(C.blue, .35)),
      ('06-stats', 'Keep score.\nForever', 'Every match, win and streak.', C.tint(C.green, .35)),
    ].indexed) {
      await board('launch/play-screens/${i + 1}-$shot.png', 1080, 1920, bg, [
        Positioned(left: 0, right: 0, top: 120, child: words(big, small, size: 112, at: CrossAxisAlignment.center)),
        Positioned(left: 225, top: 560, child: phone(shot, 630)),
      ]);
    }

    // The crew, for the README and the site.
    await board('docs/media/crew.png', 1600, 330, C.paper, [
      for (final (i, (look, mood)) in const [
        ([3, 5, 1, 1, 0], Mood.idle),
        ([shapeCount + 0, 0, 0, 0, 0], Mood.wink),
        ([1, 3, 0, 1, 1], Mood.happy),
        ([shapeCount + 4, 4, 0, 1, 0], Mood.cheer),
        ([0, 0, 0, 0, 5], Mood.idle),
        ([shapeCount + 7, 7, 0, 2, 0], Mood.idle),
        ([4, 1, 0, 1, 7], Mood.love),
      ].indexed)
        Positioned(
          left: 20 + i * 224,
          top: 20,
          child: Buddy(look, size: 230, mood: mood, alive: false, gaze: Offset((i - 3) * -.25, .1)),
        ),
    ]);
    debugDisableShadows = true;
  });
}
