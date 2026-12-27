import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import 'theme.dart';

enum Mood { idle, happy, sad, shock, think, sleep, love, angry, wink, cheer }

/// A look is [body, colour, eyes, mouth, topper].
/// Bodies 0..8 are soft shapes, the rest are people. People bring their own hair,
/// so toppers only apply to shapes.
const shapeCount = 9, peopleCount = 10, bodyCount = shapeCount + peopleCount;

/// The elephant this app is dedicated to.
const dumbo = 8;
const colourCount = 8, eyeCount = 7, mouthCount = 6, topperCount = 10;
const shapeNames = ['Puff', 'Cloud', 'Bloom', 'Flame', 'Star', 'Ghost', 'Cub', 'Pillow', 'Dumbo'];
const peopleNames = ['Headphones', 'Curls', 'Bob', 'Cap', 'Buns', 'Beanie', 'Waves', 'Shades', 'Braids', 'Bowl cut'];

bool isShape(List<int> look) => look[0] % bodyCount < shapeCount;

List<int> randomLook([Random? r]) {
  final rng = r ?? Random();
  return [
    for (final n in const [bodyCount, colourCount, eyeCount, mouthCount, topperCount]) rng.nextInt(n),
  ];
}

Color lookColor(List<int> look) => C.looks[look[1] % colourCount];

/// The body picture, for places that can only show a file.
String facePicture(List<int> look) => 'assets/cast/${Art.namesFor(look).first}.webp';

/// Pictures shared by every character on screen, loaded once.
abstract final class Art {
  static final Map<String, ui.Image> _ready = {};
  static final Map<String, Future<void>> _loading = {};
  static final version = ValueNotifier(0);

  static ui.Image? of(String name) {
    final img = _ready[name];
    if (img == null) {
      _loading[name] ??= load(name).then((_) => version.value++);
    }
    return img;
  }

  static Future<void> load(String name) async {
    if (_ready.containsKey(name)) return;
    final data = await rootBundle.loadBuffer('assets/cast/$name.webp');
    // Weak phones and battery saver get smaller pictures: a third of the memory.
    final codec = await ui.instantiateImageCodecFromBuffer(data, targetWidth: Calm.on.value ? 260 : null);
    _ready[name] = (await codec.getNextFrame()).image;
    codec.dispose();
  }

  static List<String> namesFor(List<int> l) {
    final b = l[0] % bodyCount, t = l[4] % topperCount;
    return b < shapeCount ? ['b$b${l[1] % colourCount}', if (t > 0) 't$t'] : ['p${b - shapeCount}'];
  }

  static Future<void> forLooks(Iterable<List<int>> looks) => Future.wait([for (final l in looks) ...namesFor(l).map(load)]);
}

/// A character. It blinks, glances and breathes in short bursts, then rests,
/// so a screen full of them costs nothing in between.
class Buddy extends StatefulWidget {
  const Buddy(this.look, {super.key, this.size = 64, this.mood = Mood.idle, this.alive = true, this.gaze, this.disc = true});
  final List<int> look;
  final double size;
  final Mood mood;
  final bool alive;

  /// Fixed look direction, -1..1 each way.
  final Offset? gaze;

  /// Stands in front of a soft circle. Off for big heroes.
  final bool disc;

  @override
  State<Buddy> createState() => _BuddyState();
}

class _BuddyState extends State<Buddy> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  Timer? _next;
  bool _hop = false;
  Offset _from = Offset.zero, _to = Offset.zero;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    Calm.on.addListener(_plan);
    _plan();
  }

  void _plan() {
    _next?.cancel();
    if (!widget.alive || Calm.on.value) return;
    _next = Timer(Duration(milliseconds: 1500 + _rng.nextInt(3600)), () {
      if (mounted && TickerMode.valuesOf(context).enabled) _play(hop: false);
      _plan();
    });
  }

  void _play({required bool hop}) {
    _hop = hop;
    _from = _to;
    _to = _rng.nextInt(3) == 0 ? Offset.zero : Offset(_rng.nextDouble() * 2 - 1, _rng.nextDouble() * 1.2 - .6);
    _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(Buddy old) {
    super.didUpdateWidget(old);
    if ((old.mood != widget.mood || !_same(old.look, widget.look)) && !Calm.on.value && widget.alive) _play(hop: true);
    if (old.alive != widget.alive) _plan();
  }

  static bool _same(List<int> a, List<int> b) {
    for (var i = 0; i < 5; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    Calm.on.removeListener(_plan);
    _next?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: Listenable.merge([_c, Art.version]),
      builder: (_, _) {
        final t = _c.value, on = _c.isAnimating;
        final blink = on && !_hop ? (1 - ((t * 900 - 90).abs() / 90)).clamp(0.0, 1.0) : 0.0;
        // A hop squashes, stretches and settles. A glance is one slow breath.
        final squash = !on
            ? 0.0
            : _hop
            ? sin(t * pi * 3) * pow(1 - t, 1.4) * .13
            : sin(t * pi) * -.018;
        return CustomPaint(
          size: Size.square(widget.size),
          painter: BuddyPainter(
            widget.look,
            widget.mood,
            images: [for (final n in Art.namesFor(widget.look)) Art.of(n)],
            blink: blink,
            squash: squash.toDouble(),
            sway: on ? sin(t * pi * (_hop ? 4 : 2)) * (1 - t) * (_hop ? 1 : .55) : 0,
            flap: on ? pow(sin(t * pi * 3), 2) * (1 - t * .5) : 0,
            gaze: widget.gaze ?? Offset.lerp(_from, _to, Ease.out.transform(t))!,
            disc: widget.disc,
          ),
        );
      },
    ),
  );
}

/// Where each shape wears things: [hat and hair, sprout and ears], in the
/// units of the 3D scene.
const _wear = [
  (.42, .53), (.46, .68), (.46, .64), (.30, .52), (.32, .52), (.50, .67), (.42, .49), (.46, .47), (.42, .52), //
];

/// 3D body and topper are pictures; eyes and mouth are drawn live between them.
class BuddyPainter extends CustomPainter {
  BuddyPainter(
    this.look,
    this.mood, {
    required this.images,
    this.blink = 0,
    this.squash = 0,
    this.sway = 0,
    num flap = 0,
    this.gaze = Offset.zero,
    this.disc = true,
  }) : flap = flap.toDouble();
  final List<int> look;
  final Mood mood;
  final List<ui.Image?> images;
  final double blink, squash;

  /// -1..1, how far the soft body leans, and 0..1, how far ears fold.
  final double sway, flap;
  final Offset gaze;
  final bool disc;

  static const ink = Color(0xFF14131A);

  static Paint line(double w, [Color c = ink]) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width, shape = isShape(look), body = look[0] % bodyCount;
    canvas.save();
    if (disc) {
      final c = lookColor(look), centre = Offset(s * .5, s * .56), r = s * .43;
      final circle = Rect.fromCircle(center: centre, radius: r);
      canvas.drawCircle(centre, r, Paint()..color = C.tint(c, .66));
      // Heads may rise out of the circle, shoulders may not.
      if (!shape)
        canvas.clipPath(
          Path()
            ..addOval(circle)
            ..addRect(Rect.fromLTWH(0, 0, s, s * .56)),
        );
    }
    // Everything below uses a field where 1.0 is the picture's width.
    final fit = disc ? (shape ? .88 : .92) : 1.0;
    canvas
      ..translate(s / 2, s * (disc ? .985 : 1.0))
      ..scale(s * fit * (1 + squash), s * fit * (1 - squash))
      ..translate(-.5, disc && shape ? -.97 : -1.0);

    void draw(ui.Image? img, [double dy = 0]) {
      if (img == null) return;
      if (sway == 0 && flap == 0) {
        canvas.drawImageRect(
          img,
          Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
          Rect.fromLTWH(0, dy, 1, 1),
          Paint()..filterQuality = FilterQuality.medium,
        );
        return;
      }
      // Moving: the same picture on a small rubber sheet.
      final at = <Offset>[], tex = <Offset>[];
      for (var y = 0; y <= _cells; y++) {
        for (var x = 0; x <= _cells; x++) {
          final p = Offset(x / _cells, y / _cells);
          at.add(_bend(p + Offset(0, dy), body));
          tex.add(Offset(p.dx * img.width, p.dy * img.height));
        }
      }
      canvas.drawVertices(
        ui.Vertices(VertexMode.triangles, at, textureCoordinates: tex, indices: _sheet),
        BlendMode.srcOver,
        Paint()..shader = ImageShader(img, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage, filterQuality: FilterQuality.medium),
      );
    }

    draw(images[0]);
    _face(canvas, shape, body);
    if (images.length > 1) {
      final t = look[4] % topperCount;
      final (hat, tip) = _wear[body];
      final up = t == 7 ? .50 : (t == 1 || t == 8 || t == 9 ? tip : hat);
      // Bodies and toppers were photographed with cameras .25 apart in height.
      draw(images[1], (.25 - up) / 2.3);
    }
    canvas.restore();
  }

  static const _cells = 12;
  static final _sheet = [
    for (var y = 0; y < _cells; y++)
      for (var x = 0; x < _cells; x++)
        for (final (a, b) in const [(0, 0), (1, 0), (0, 1), (1, 0), (1, 1), (0, 1)]) (y + b) * (_cells + 1) + x + a,
  ];

  /// Leans more towards the top, like jelly. The elephant also folds its ears
  /// and swings its trunk.
  Offset _bend(Offset p, int body) {
    final h = (1 - p.dy).clamp(0.0, 1.2), shape = body < shapeCount;
    var x = p.dx + sway * (shape ? .045 : .018) * h * h, y = p.dy;
    if (body == dumbo) {
      final side = p.dx < .5 ? -1.0 : 1.0, out = ((p.dx - .5).abs() - .235).clamp(0.0, 1.0);
      if (p.dy < .72) {
        x -= side * out * .42 * flap;
        y += out * .16 * flap;
      }
      final trunk = _soft(.60, .74, p.dy) * (1 - _soft(.10, .20, (p.dx - .56).abs()));
      x += sway * .05 * trunk;
      y -= flap * .018 * trunk;
    }
    return Offset(x, y);
  }

  static double _soft(double a, double b, double v) {
    final t = ((v - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  void _face(Canvas canvas, bool shape, int body) {
    canvas.save();
    // The face rides on the leaning body.
    canvas.translate(_bend(const Offset(.5, .5), shape ? 0 : body).dx - .5, 0);
    // Scene units to picture units, for points on the front of the face.
    final (view, camera, eyeY, gap, mouthY) = shape ? (2.3, .10, body == dumbo ? .07 : .03, body == dumbo ? .30 : .225, -.17) : (2.6, .03, .145, .215, -.195);
    final k = 1.085 / view;
    canvas
      ..translate(.5, .5 + camera / view)
      ..scale(k);
    final drift = Offset(gaze.dx * .022, gaze.dy * .018);
    canvas.translate(drift.dx, drift.dy);
    final dark = shape && look[1] % colourCount == 7;
    if (!(body == shapeCount + 7)) _eyes(canvas, look[2] % eyeCount, Offset(gap, -eyeY), dark, shape);
    if (body == dumbo) {
      // The trunk takes the middle, so the smile sits beside it.
      canvas
        ..translate(-.175, .315)
        ..rotate(.20)
        ..scale(.74);
      _mouth(canvas, look[3] % mouthCount, Offset.zero, dark);
    } else {
      _mouth(canvas, look[3] % mouthCount, Offset(0, -mouthY), dark);
    }
    canvas.restore();
  }

  void _eyes(Canvas canvas, int kind, Offset at, bool dark, bool shape) {
    final c = dark ? C.paper : ink, pen = line(.042, c);
    void each(void Function(Offset o, int side) f) {
      f(Offset(-at.dx, at.dy), -1);
      f(at, 1);
    }

    void arc(Offset o, {required bool up}) =>
        canvas.drawArc(Rect.fromCenter(center: o + Offset(0, up ? .02 : -.02), width: .15, height: .13), up ? pi + .25 : .25, pi - .5, false, pen);

    // Glossy bead, the same as the ones on the 3D objects.
    void bead(Offset o, {double w = .062, double h = .092}) {
      final open = max(.12, 1 - blink), r = Rect.fromCenter(center: o, width: w * 2, height: h * 2 * open);
      if (dark) {
        canvas.drawOval(r, Paint()..color = C.paper);
        return;
      }
      canvas.drawOval(r, Paint()..shader = const RadialGradient(center: Alignment(.1, .75), radius: .9, colors: [Color(0xFF4B4658), ink]).createShader(r));
      if (open > .5) {
        canvas
          ..drawOval(Rect.fromCenter(center: o + Offset(-w * .25 + gaze.dx * .012, -h * .40), width: w * .72, height: h * .52), Paint()..color = C.paper)
          ..drawCircle(o + Offset(w * .32, h * .32), w * .17, Paint()..color = const Color(0xB3FFFFFF));
      }
    }

    void googly(Offset o, {double r = .115, double pupil = .60, bool lid = false}) {
      final open = max(.08, 1 - blink), ball = Rect.fromCenter(center: o, width: r * 2, height: r * 2.1 * open);
      canvas.drawOval(ball.shift(const Offset(0, .012)), Paint()..color = const Color(0x26000000));
      canvas.drawOval(
        ball,
        Paint()..shader = const RadialGradient(center: Alignment(-.2, -.4), colors: [C.paper, Color(0xFFE6E6F0)], stops: [.55, 1]).createShader(ball),
      );
      canvas
        ..save()
        ..clipPath(Path()..addOval(ball));
      final p = o + Offset(gaze.dx * r * .36, gaze.dy * r * .36);
      canvas
        ..drawCircle(p, r * pupil, Paint()..color = ink)
        ..drawCircle(p + Offset(-r * .18, -r * .22), r * .19, Paint()..color = C.paper);
      if (lid) canvas.drawRect(Rect.fromLTWH(o.dx - r, o.dy - r * 1.2, r * 2, r * 1.12), Paint()..color = ink);
      canvas.restore();
    }

    void shades() {
      final p = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4A4A5E), ink, ink],
        ).createShader(Rect.fromLTWH(-.42, at.dy - .12, .84, .26));
      each((o, side) {
        final r = Rect.fromCenter(center: o + Offset(side * .018, .012), width: .34, height: .23);
        canvas
          ..drawRRect(
            RRect.fromRectAndCorners(
              r,
              topLeft: const Radius.circular(.05),
              topRight: const Radius.circular(.05),
              bottomLeft: const Radius.circular(.11),
              bottomRight: const Radius.circular(.11),
            ),
            p,
          )
          ..drawLine(r.topLeft + const Offset(.06, .16), r.topLeft + const Offset(.13, .05), line(.022, const Color(0x99FFFFFF)));
      });
      canvas.drawLine(Offset(-.08, at.dy - .05), Offset(.08, at.dy - .05), line(.035));
    }

    void heart(Offset o) {
      final h = Path()
        ..moveTo(o.dx, o.dy + .10)
        ..cubicTo(o.dx - .20, o.dy - .02, o.dx - .10, o.dy - .15, o.dx, o.dy - .05)
        ..cubicTo(o.dx + .10, o.dy - .15, o.dx + .20, o.dy - .02, o.dx, o.dy + .10);
      canvas.drawPath(h, Paint()..color = const Color(0xFFF2365F));
    }

    void brows(double inner, double outer) =>
        each((o, side) => canvas.drawLine(o + Offset(-side * .075, inner), o + Offset(side * .085, outer), line(.034, c)));

    switch (mood) {
      case Mood.happy || Mood.cheer:
        if (kind == 5) return shades();
        return each((o, _) => arc(o, up: true));
      case Mood.sleep:
        return each((o, _) => arc(o, up: false));
      case Mood.love:
        return each((o, _) => heart(o));
      case Mood.angry:
        kind == 5 ? shades() : each((o, _) => bead(o));
        return brows(-.125, -.185);
      case Mood.sad:
        each((o, _) => bead(o + const Offset(0, .015)));
        return brows(-.185, -.135);
      case Mood.shock:
        return each((o, _) => googly(o, r: .125, pupil: .34));
      case Mood.think:
        if (kind == 5) return shades();
        each((o, _) => bead(o + const Offset(.012, -.02)));
        return brows(-.16, -.175);
      default:
    }
    if (mood == Mood.wink && kind != 5) return each((o, side) => side < 0 ? bead(o) : arc(o, up: true));
    switch (kind) {
      case 1:
        each((o, _) => googly(o));
      case 2:
        each((o, _) => arc(o, up: true));
      case 3:
        each((o, _) => googly(o, lid: true));
      case 4:
        // Side eye: one brow up.
        each((o, _) => bead(o));
        canvas
          ..drawLine(Offset(-at.dx - .08, at.dy - .13), Offset(-at.dx + .08, at.dy - .13), line(.034, c))
          ..drawLine(Offset(at.dx - .08, at.dy - .17), Offset(at.dx + .08, at.dy - .20), line(.034, c));
      case 5:
        shades();
      case 6:
        // Wide and sparkling.
        each((o, _) {
          bead(o, w: .092, h: .118);
          if (blink < .5) canvas.drawCircle(o + const Offset(.03, .045), .024, Paint()..color = const Color(0xCCFFFFFF));
        });
      default:
        // Dumbo looks at you with bigger eyes than anyone.
        each((o, _) => look[0] % bodyCount == dumbo ? bead(o, w: .080, h: .112) : bead(o));
    }
  }

  void _mouth(Canvas canvas, int kind, Offset at, bool dark) {
    final pen = line(.038, dark ? C.paper : ink);
    void laugh({double w = .125, bool tongue = false}) {
      final p = Path()
        ..moveTo(at.dx - w, at.dy - .03)
        ..quadraticBezierTo(at.dx, at.dy + .015, at.dx + w, at.dy - .03)
        ..cubicTo(at.dx + w * .95, at.dy + .15, at.dx - w * .95, at.dy + .15, at.dx - w, at.dy - .03)
        ..close();
      canvas
        ..drawPath(p, Paint()..color = const Color(0xFF3A1020))
        ..save()
        ..clipPath(p)
        ..drawOval(Rect.fromCenter(center: at + const Offset(0, .10), width: w * 1.3, height: .10), Paint()..color = const Color(0xFFFF6B7D))
        ..drawRect(Rect.fromLTWH(at.dx - w * .8, at.dy - .05, w * 1.6, .045), Paint()..color = C.paper)
        ..restore()
        ..drawPath(p, line(.018, dark ? C.paper : const Color(0xFF3A1020)));
    }

    void smile(double w) => canvas.drawArc(Rect.fromCenter(center: at + const Offset(0, -.045), width: w, height: w * .8), .35, pi - .7, false, pen);

    switch (mood) {
      case Mood.happy || Mood.cheer:
        return laugh();
      case Mood.sad:
        return canvas.drawArc(Rect.fromCenter(center: at + const Offset(0, .06), width: .17, height: .13), pi + .4, pi - .8, false, pen);
      case Mood.shock:
        return canvas.drawOval(Rect.fromCenter(center: at + const Offset(0, .015), width: .09, height: .12), Paint()..color = const Color(0xFF3A1020));
      case Mood.think:
        return canvas.drawLine(at + const Offset(-.05, .01), at + const Offset(.06, -.012), pen);
      case Mood.sleep:
        return canvas.drawOval(Rect.fromCenter(center: at, width: .055, height: .05), Paint()..color = dark ? C.paper : ink);
      case Mood.angry:
        return canvas.drawArc(Rect.fromCenter(center: at + const Offset(0, .04), width: .13, height: .07), pi + .3, pi - .6, false, pen);
      default:
    }
    switch (kind) {
      case 1:
        laugh();
      case 2: // smirk
        canvas.drawPath(
          Path()
            ..moveTo(at.dx - .06, at.dy + .012)
            ..quadraticBezierTo(at.dx + .05, at.dy + .04, at.dx + .10, at.dy - .045),
          pen,
        );
      case 3:
        canvas.drawOval(Rect.fromCenter(center: at, width: .07, height: .085), Paint()..color = const Color(0xFF3A1020));
      case 4: // cat
        canvas.drawPath(
          Path()
            ..moveTo(at.dx - .11, at.dy - .025)
            ..quadraticBezierTo(at.dx - .055, at.dy + .055, at.dx, at.dy - .02)
            ..quadraticBezierTo(at.dx + .055, at.dy + .055, at.dx + .11, at.dy - .025),
          pen,
        );
      case 5: // tongue out
        canvas.drawPath(
          Path()
            ..moveTo(at.dx - .005, at.dy + .02)
            ..lineTo(at.dx + .085, at.dy + .005)
            ..cubicTo(at.dx + .10, at.dy + .11, at.dx + .01, at.dy + .12, at.dx - .005, at.dy + .02)
            ..close(),
          Paint()..color = const Color(0xFFFF6B7D),
        );
        smile(.22);
      default:
        smile(.20);
    }
  }

  @override
  bool shouldRepaint(BuddyPainter o) =>
      o.blink != blink ||
      o.squash != squash ||
      o.sway != sway ||
      o.flap != flap ||
      o.gaze != gaze ||
      o.mood != mood ||
      o.disc != disc ||
      !_BuddyState._same(o.look, look) ||
      o.images.first != images.first ||
      o.images.last != images.last;
}

/// Runs once per frame while mounted. For the few things that truly move all the time.
class Ticking extends StatefulWidget {
  const Ticking({super.key, required this.builder});
  final Widget Function(BuildContext, double seconds) builder;
  @override
  State<Ticking> createState() => _TickingState();
}

class _TickingState extends State<Ticking> with SingleTickerProviderStateMixin {
  final _t = ValueNotifier(0.0);
  late final Ticker _k = createTicker((d) => _t.value = d.inMicroseconds / 1e6);

  @override
  void initState() {
    super.initState();
    Calm.on.addListener(_sync);
    _sync();
  }

  void _sync() => Calm.on.value ? _k.stop() : (_k.isActive ? null : _k.start());

  @override
  void dispose() {
    Calm.on.removeListener(_sync);
    _k.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: _t, builder: (c, t, _) => widget.builder(c, t));
}
