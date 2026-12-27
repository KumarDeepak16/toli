import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:solar_icons/solar_icons.dart';

import '../games/doodle.dart';
import '../net/room.dart';
import 'kit.dart';
import 'theme.dart';

/// Turns a stroke (1000 x 1000 space) into a brush-like outline.
Path strokePath(List<int> s) {
  final size = s[1].toDouble();
  final pts = [for (var i = 2; i < s.length; i += 2) PointVector(s[i].toDouble(), s[i + 1].toDouble())];
  if (pts.length < 2 || pts.every((p) => (p.dx - pts[0].dx).abs() + (p.dy - pts[0].dy).abs() < 3)) {
    return Path()..addOval(Rect.fromCircle(center: Offset(pts[0].dx, pts[0].dy), radius: size / 2));
  }
  final o = getStroke(pts, options: StrokeOptions(size: size, thinning: .32, smoothing: .6, streamline: .42, simulatePressure: true, isComplete: true));
  final p = Path();
  if (o.isEmpty) return p;
  p.moveTo(o.first.dx, o.first.dy);
  for (var i = 1; i < o.length; i++) {
    final a = o[i], b = o[(i + 1) % o.length];
    p.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
  }
  return p..close();
}

/// A drawing in progress. Finished strokes and the live one repaint
/// separately, so a full canvas draws as fast as an empty one.
class Drawing {
  Drawing({this.onStroke, this.onUndo, this.onClear});
  final void Function(List<int>)? onStroke;
  final VoidCallback? onUndo, onClear;

  final List<List<int>> strokes = [];
  final List<Path> _paths = [];
  final done = ValueNotifier(0), live = ValueNotifier(0), tools = ValueNotifier(0);
  List<int>? _now;
  int pen = 0, size = 16;

  int get _points => strokes.fold(0, (n, s) => n + s.length);

  void load(Strokes s) {
    strokes
      ..clear()
      ..addAll(s);
    _paths
      ..clear()
      ..addAll(s.map(strokePath));
    done.value++;
  }

  void down(Offset p) {
    if (strokes.length >= Doodle.maxStrokes || _points > Doodle.maxPoints - 200) return toast('Canvas is full. Undo a little');
    _now = [pen, size, p.dx.round().clamp(0, 1000), p.dy.round().clamp(0, 2400)];
    live.value++;
  }

  void move(Offset p) {
    final s = _now;
    if (s == null) return;
    final x = p.dx.round().clamp(0, 1000), y = p.dy.round().clamp(0, 2400);
    // Tiny moves add data, not detail.
    if ((x - s[s.length - 2]).abs() + (y - s.last).abs() < 5) return;
    s
      ..add(x)
      ..add(y);
    live.value++;
    if (s.length > 1500) {
      up();
      down(p);
    }
  }

  void up() {
    final s = _now;
    if (s == null) return;
    _now = null;
    if (s.length == 4) s.addAll([s[2], s[3]]);
    strokes.add(s);
    _paths.add(strokePath(s));
    done.value++;
    live.value++;
    onStroke?.call(s);
  }

  void undo() {
    if (strokes.isEmpty) return;
    strokes.removeLast();
    _paths.removeLast();
    done.value++;
    onUndo?.call();
  }

  void clear() {
    strokes.clear();
    _paths.clear();
    _now = null;
    done.value++;
    live.value++;
    onClear?.call();
  }

  void pick({int? pen, int? size}) {
    this.pen = pen ?? this.pen;
    this.size = size ?? this.size;
    tools.value++;
  }

  void dispose() {
    done.dispose();
    live.dispose();
    tools.dispose();
  }
}

void _draw(Canvas c, Size size, Iterable<(int, Path)> items) {
  c
    ..clipRect(Offset.zero & size)
    ..scale(size.width / 1000);
  for (final (pen, path) in items) {
    c.drawPath(path, Paint()..color = C.pens[pen]);
  }
}

class _Done extends CustomPainter {
  _Done(this.ink) : super(repaint: ink.done);
  final Drawing ink;
  @override
  void paint(Canvas c, Size s) => _draw(c, s, [for (var i = 0; i < ink.strokes.length; i++) (ink.strokes[i][0], ink._paths[i])]);
  @override
  bool shouldRepaint(_Done o) => o.ink != ink;
}

class _Live extends CustomPainter {
  _Live(this.ink) : super(repaint: ink.live);
  final Drawing ink;
  @override
  void paint(Canvas c, Size s) => _draw(c, s, [if (ink._now case final n?) (n[0], strokePath(n))]);
  @override
  bool shouldRepaint(_Live o) => o.ink != ink;
}

/// The sheet you draw on, as big as the space it gets. One finger draws, extra
/// fingers are ignored.
class Pad extends StatefulWidget {
  const Pad(this.ink, {super.key, this.enabled = true});
  final Drawing ink;
  final bool enabled;
  @override
  State<Pad> createState() => _PadState();
}

class _PadState extends State<Pad> {
  int? _finger;

  @override
  void didUpdateWidget(Pad old) {
    super.didUpdateWidget(old);
    // Time is up mid-stroke: keep what was drawn.
    if (old.enabled && !widget.enabled) {
      _finger = null;
      widget.ink.up();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      Offset at(PointerEvent e) => e.localPosition * (1000 / b.maxWidth);
      void lift(PointerEvent e) {
        if (e.pointer != _finger) return;
        _finger = null;
        widget.ink.up();
      }

      return Semantics(
        label: 'Drawing canvas',
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (_finger != null || !widget.enabled) return;
            _finger = e.pointer;
            widget.ink.down(at(e));
          },
          onPointerMove: (e) => e.pointer == _finger ? widget.ink.move(at(e)) : null,
          onPointerUp: lift,
          onPointerCancel: lift,
          child: ColoredBox(
            color: C.paper,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(child: CustomPaint(painter: _Done(widget.ink))),
                RepaintBoundary(child: CustomPaint(painter: _Live(widget.ink))),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Pens, brush sizes, eraser, undo, clear.
class InkTools extends StatelessWidget {
  const InkTools(this.ink, {super.key});
  final Drawing ink;
  static const sizes = [8, 16, 34, 70];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ink.tools,
    builder: (_, _, _) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (var i = 0; i < 9; i++)
              Expanded(
                child: Semantics(
                  selected: ink.pen == i,
                  child: Tap(
                    onTap: () => ink.pick(pen: i),
                    label: 'Colour ${i + 1}',
                    scale: .88,
                    child: SizedBox(
                      height: 44,
                      child: Center(
                        child: AnimatedContainer(
                          duration: Ease.fast,
                          curve: Ease.out,
                          width: ink.pen == i ? 34 : 26,
                          height: ink.pen == i ? 34 : 26,
                          decoration: BoxDecoration(
                            color: C.pens[i],
                            shape: BoxShape.circle,
                            border: Border.all(color: C.paper, width: ink.pen == i ? 4 : 2),
                            boxShadow: [if (ink.pen == i) const BoxShadow(color: Color(0x55000000), blurRadius: 6)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(builder: (_, b) => _brushes(min(46, b.maxWidth / 7 - 4))),
      ],
    ),
  );

  Widget _brushes(double side) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (final (i, s) in sizes.indexed)
        Semantics(
          selected: ink.size == s,
          child: Tap(
            onTap: () => ink.pick(size: s),
            label: 'Brush size ${i + 1}',
            child: AnimatedContainer(
              duration: Ease.fast,
              width: side,
              height: side,
              decoration: BoxDecoration(color: ink.size == s ? C.ink : C.paper, shape: BoxShape.circle),
              child: Center(
                child: Container(
                  width: 6.0 + i * 6,
                  height: 6.0 + i * 6,
                  decoration: BoxDecoration(color: ink.size == s ? C.paper : C.ink, shape: BoxShape.circle),
                ),
              ),
            ),
          ),
        ),
      Dot(SolarIconsBold.eraser, 'Eraser', size: side, bg: ink.pen == 9 ? C.ink : C.paper, fg: ink.pen == 9 ? C.paper : C.ink, onTap: () => ink.pick(pen: 9)),
      Dot(SolarIconsBold.undoLeft, 'Undo', size: side, bg: C.paper, onTap: ink.undo),
      Dot(SolarIconsBold.trashBinMinimalistic, 'Clear', size: side, bg: C.paper, onTap: ink.clear),
    ],
  );
}

/// A finished drawing. With [replay] it draws itself once.
class Sketch extends StatefulWidget {
  const Sketch(this.strokes, {super.key, this.replay = false, this.radius = 24});
  final Strokes strokes;
  final bool replay;
  final double radius;
  @override
  State<Sketch> createState() => _SketchState();
}

class _SketchState extends State<Sketch> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: min(1600, 300 + widget.strokes.length * 60)),
    value: widget.replay ? 0 : 1,
  );
  late List<(int, Path)> _items = _build();

  List<(int, Path)> _build() => [for (final s in widget.strokes) (s[0], strokePath(s))];

  @override
  void initState() {
    super.initState();
    if (widget.replay) _c.forward();
  }

  @override
  void didUpdateWidget(Sketch old) {
    super.didUpdateWidget(old);
    if (!identical(old.strokes, widget.strokes)) _items = _build();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: ColoredBox(
        color: C.paper,
        child: RepaintBoundary(child: CustomPaint(painter: _SketchPainter(_items, _c))),
      ),
    ),
  );
}

class _SketchPainter extends CustomPainter {
  _SketchPainter(this.items, this.t) : super(repaint: t);
  final List<(int, Path)> items;
  final Animation<double> t;

  @override
  void paint(Canvas c, Size s) {
    if (items.isEmpty) return;
    // Phones have different shapes, so a drawing is centred and scaled to fit.
    final box = items.map((e) => e.$2.getBounds()).reduce((a, b) => a.expandToInclude(b)).inflate(40);
    final k = min(s.width / max(box.width, 620), s.height / max(box.height, 620));
    c
      ..clipRect(Offset.zero & s)
      ..translate(s.width / 2 - box.center.dx * k, s.height / 2 - box.center.dy * k)
      ..scale(k);
    for (final (pen, path) in items.take((items.length * t.value).ceil())) {
      c.drawPath(path, Paint()..color = C.pens[pen]);
    }
  }

  @override
  bool shouldRepaint(_SketchPainter o) => o.items != items;
}
