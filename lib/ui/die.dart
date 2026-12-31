import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import 'buddy.dart';
import 'kit.dart';
import 'more.dart';
import 'theme.dart';

/// The die and a line of words: under each other on a tall phone, side by side on a short one.
class DicePad extends StatefulWidget {
  const DicePad(
    this.thrown,
    this.beat, {
    super.key,
    required this.from,
    required this.to,
    required this.seed,
    required this.color,
    required this.full,
    required this.text,
    required this.onRoll,
    this.look,
    this.note = '',
  });
  final Animation<double> thrown, beat;
  final int from, to, seed;

  /// Of whoever plays. The die is [full] of it when it is this phone's turn, else white.
  final Color color;
  final bool full;
  final String text;

  /// Whoever plays, and a second line. With a face the die lies on a card of its own.
  final List<int>? look;
  final String note;

  /// Null when it is not time to roll.
  final VoidCallback? onRoll;

  @override
  State<DicePad> createState() => _DicePadState();
}

class _DicePadState extends State<DicePad> {
  final _spot = GlobalKey();

  /// Where the finger pushed the die, and the way the throw on screen goes. Null leaves it to chance,
  /// as for everybody else's throws.
  double? _pushed, _way;
  Offset _slid = Offset.zero;

  @override
  void didUpdateWidget(DicePad old) {
    super.didUpdateWidget(old);
    if (old.seed == widget.seed) return;
    _way = _pushed;
    _pushed = null;
  }

  void _roll() => widget.onRoll?.call();

  /// A tap beside the middle of the die sends it to that side, one in the middle or on the words anywhere.
  void _down(PointerDownEvent e) {
    _slid = Offset.zero;
    _pushed = null;
    if (_spot.currentContext?.findRenderObject() case final RenderBox die when widget.onRoll != null) {
      final at = die.globalToLocal(e.position) - die.size.center(Offset.zero);
      if (at.distance > die.size.width * .12 && at.distance < die.size.width * .7) _pushed = at.direction;
    }
  }

  /// A swipe rolls it the way the finger goes, at once.
  void _slide(DragUpdateDetails d) {
    final before = _slid.distance;
    _slid += d.delta;
    if (widget.onRoll == null || before >= 14 || _slid.distance < 14) return;
    _pushed = _slid.direction;
    Buzz.light();
    _roll();
  }

  Widget _swipes(Widget child) => Listener(
    onPointerDown: _down,
    child: GestureDetector(onPanUpdate: widget.onRoll == null ? null : _slide, excludeFromSemantics: true, child: child),
  );

  @override
  Widget build(BuildContext context) {
    final roomy = Dock.fits(context);
    if (widget.look case final l?) return _card(l, roomy);
    return _swipes(
      Tap(
        sound: null,
        scale: .95,
        label: widget.onRoll != null ? 'Roll the die' : widget.text,
        onTap: _roll,
        child: Flex(
          direction: roomy ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: [
            _die(roomy ? 112 : 76),
            SizedBox(width: 12, height: roomy ? 2 : 0),
            // The old words go at once, so two lines never lie on each other.
            Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: Ease.fast,
                reverseDuration: Duration.zero,
                child: Text(widget.text, key: ValueKey(widget.text), maxLines: 1, style: T.display(23)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _die(double size) => SizedBox.square(
    key: _spot,
    dimension: size,
    child: RepaintBoundary(
      child: TweenAnimationBuilder<Color?>(
        duration: Ease.base,
        tween: ColorTween(end: widget.full ? widget.color : C.paper),
        builder: (_, body, _) => CustomPaint(
          painter: Dice(
            widget.thrown,
            widget.beat,
            from: widget.from,
            to: widget.to,
            seed: widget.seed,
            dots: widget.color,
            body: body!,
            ask: widget.onRoll != null,
            way: _way,
          ),
        ),
      ),
    ),
  );

  /// Whose turn it is, what happened, and the die, in one card that lights up when it is yours.
  Widget _card(List<int> face, bool roomy) => _swipes(
    Tap(
      sound: null,
      scale: .97,
      label: widget.onRoll != null ? 'Roll the die. ${widget.note}' : '${widget.text}. ${widget.note}',
      onTap: _roll,
      child: AnimatedContainer(
        duration: Ease.base,
        constraints: const BoxConstraints(maxWidth: 380),
        height: roomy ? 104 : 76,
        padding: const EdgeInsets.fromLTRB(12, 0, 6, 0),
        decoration: BoxDecoration(
          color: C.tint(widget.color, widget.onRoll != null ? .7 : .86),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: widget.onRoll != null ? widget.color : C.paper, width: 2.5),
          boxShadow: const [BoxShadow(color: Color(0x1F2A2550), blurRadius: 14, offset: Offset(0, 5))],
        ),
        child: Row(
          children: [
            Buddy(face, size: roomy ? 56 : 46, alive: false, mood: widget.onRoll != null ? Mood.happy : Mood.idle),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(widget.text, maxLines: 1, style: T.display(23)),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(widget.note, maxLines: 1, style: T.body(15.5, weight: 620, color: C.dim)),
                  ),
                ],
              ),
            ),
            _die(roomy ? 100 : 74),
          ],
        ),
      ),
    ),
  );
}

/// A small white cube: tumbles in space, three bounces, and lies flat on [to].
/// Its dots take the colour of whoever plays.
class Dice extends CustomPainter {
  Dice(this.t, this.beat, {required this.from, required this.to, required this.seed, required this.dots, required this.body, required this.ask, this.way})
    : super(repaint: Listenable.merge([t, beat]));
  final Animation<double> t, beat;

  /// How long a throw takes, and when in it the die lies still.
  static const throwMs = 1240, landMs = 820;
  final int from, to, seed;

  /// White dots on a coloured die, coloured dots on a white one.
  final Color dots, body;
  final bool ask;

  /// The way it rolls over the table, as an angle on screen. By chance when null.
  final double? way;

  /// Turns the front of the cube to where this number sits. Opposite sides add up to seven.
  static Matrix4 _side(int n) => switch (n) {
    1 => Matrix4.identity(),
    2 => Matrix4.rotationY(pi / 2),
    3 => Matrix4.rotationX(pi / 2),
    4 => Matrix4.rotationX(-pi / 2),
    5 => Matrix4.rotationY(-pi / 2),
    _ => Matrix4.rotationY(pi),
  };

  static const _pips = {
    1: [(0.0, 0.0)],
    2: [(-1.0, -1.0), (1.0, 1.0)],
    3: [(-1.0, -1.0), (0.0, 0.0), (1.0, 1.0)],
    4: [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)],
    5: [(-1.0, -1.0), (1.0, -1.0), (0.0, 0.0), (-1.0, 1.0), (1.0, 1.0)],
    6: [(-1.0, -1.0), (1.0, -1.0), (-1.0, 0.0), (1.0, 0.0), (-1.0, 1.0), (1.0, 1.0)],
  };

  /// Height of the bounces, in time with the knocks in dice.mp3.
  static double _height(double ms) {
    for (final (a, b, h) in const [(60.0, 420.0, 1.0), (420.0, 660.0, .34), (660.0, 820.0, .12)]) {
      if (ms >= a && ms < b) return h * sin((ms - a) / (b - a) * pi);
    }
    return 0;
  }

  @override
  void paint(Canvas c, Size s) {
    final calm = Calm.on.value, ms = t.value * throwMs, moving = ms < landMs;
    // With less motion it still rolls, but only once around and low.
    final up = _height(ms) * (calm ? .4 : 1), e = moving ? const Cubic(.3, .5, .4, 1).transform(ms / landMs) : 1.0;
    final wait = ask && t.value == 1 ? sin(beat.value * 2 * pi) : 0.0;
    final k = s.width * .29,
        rest = s.center(Offset.zero),
        // Pushed, it runs a little that way and comes back.
        run = way == null || !moving
            ? Offset.zero
            : Offset.fromDirection(way!, sin(e * pi) * s.width * (calm ? .08 : .2)),
        o = rest + run - Offset(0, up * s.height * .55 + wait.abs() * 2);
    c.drawOval(
      Rect.fromCenter(center: rest + run + Offset(0, k * 1.3), width: k * 2 * (1 - up * .4), height: k * .4 * (1 - up * .4)),
      Paint()
        ..color = const Color(0xFF2A2550).withValues(alpha: .16 - up * .08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    // From the old number to the new one, plus whole turns about a slanted axis.
    // Both ends are exact, so nothing jumps.
    final r = Random(seed), axis = Matrix4.rotationZ(way == null ? r.nextDouble() * 2 * pi : way! + pi);
    final spin = axis.multiplied(Matrix4.rotationY((1 - e) * (calm ? 2 : 4) * pi)).multiplied(Matrix4.inverted(axis));
    // It tumbles in space but comes to rest flat, like everything else on the table.
    final view = Matrix4.rotationX(-.4 * (1 - e)).multiplied(Matrix4.rotationY(.4 * (1 - e)));
    final turn = Matrix4Tween(begin: Matrix4.inverted(_side(from)), end: Matrix4.inverted(_side(to))).lerp(e);

    c
      ..save()
      ..translate(o.dx, o.dy)
      ..rotate(wait * .06);
    _cube(c, view.multiplied(spin).multiplied(turn), k);
    c.restore();
  }

  void _cube(Canvas c, Matrix4 m, double k) {
    const round = .30;
    final h = 1 - round;
    Offset flat(double x, double y, double z) =>
        Offset(m.entry(0, 0) * x + m.entry(0, 1) * y + m.entry(0, 2) * z, m.entry(1, 0) * x + m.entry(1, 1) * y + m.entry(1, 2) * z) * k;
    final hull = Path()
      ..addPolygon(
        _hull([
          for (final x in [-h, h])
            for (final y in [-h, h])
              for (final z in [-h, h]) flat(x, y, z),
        ]),
        true,
      );
    // Outline of a cube with round edges: the hull of its corners, with a fat round pen.
    final full = body != C.paper, dark = full ? C.deep(body, .30) : const Color(0xFFBFBAD3);
    final skin = Paint()
      ..shader = ui.Gradient.linear(
        Offset(-k, -k * 1.3),
        Offset(k * .8, k * 1.4),
        [C.tint(body, full ? .16 : 0), body, full ? C.deep(body, .12) : const Color(0xFFE6E3F0)],
        const [0, .5, 1],
      );
    // The same thin foot as the squares of the board.
    final foot = Paint()..color = full ? C.deep(body, .36) : const Color(0xFFC3BED9);
    final low = hull.shift(Offset(0, k * .15));
    c
      ..drawPath(low, foot)
      ..drawPath(
        low,
        foot
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = round * 2 * k,
      )
      ..drawPath(hull, skin)
      ..drawPath(
        hull,
        skin
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = round * 2 * k,
      );
    final ink = Paint()..color = full ? C.paper : C.deep(dots, .12);
    for (var n = 1; n <= 6; n++) {
      final f = m.multiplied(_side(n)), nx = f.entry(0, 2), ny = f.entry(1, 2), nz = f.entry(2, 2);
      if (nz < .04) continue;
      // Light from the top left, in front.
      final light = (nx * -.26 + ny * -.44 + nz * .86).clamp(0.0, 1.0), base = Color.lerp(dark, body, min(1, light * 1.2))!;
      final face = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: .86), const Radius.circular(.34));
      c
        ..save()
        ..transform(
          (Matrix4.diagonal3Values(k, k, k)
                ..multiply(f)
                ..translateByDouble(0, 0, 1, 1))
              .storage,
        )
        ..drawRRect(face, Paint()..color = base);
      final dot = n == 1 ? .27 : .18;
      for (final (x, y) in _pips[n]!) {
        // Pressed in a little: a darker rim on top, the dot just below it.
        c
          ..drawCircle(Offset(x * .46, y * .46 - .03), dot, Paint()..color = C.deep(full ? base : dots, .34))
          ..drawCircle(Offset(x * .46, y * .46), dot * .94, ink);
      }
      c.restore();
    }
  }

  static List<Offset> _hull(List<Offset> p) {
    p.sort((a, b) => a.dx == b.dx ? a.dy.compareTo(b.dy) : a.dx.compareTo(b.dx));
    List<Offset> half(Iterable<Offset> pts) {
      final h = <Offset>[];
      for (final q in pts) {
        while (h.length > 1 && (h.last - h[h.length - 2]).dx * (q - h.last).dy - (h.last - h[h.length - 2]).dy * (q - h.last).dx <= 0) {
          h.removeLast();
        }
        h.add(q);
      }
      return h..removeLast();
    }

    return [...half(p), ...half(p.reversed)];
  }

  @override
  bool shouldRepaint(Dice o) => o.to != to || o.from != from || o.seed != seed || o.dots != dots || o.body != body || o.ask != ask || o.way != way;
}
