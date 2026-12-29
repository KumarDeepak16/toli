import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:perfect_freehand/perfect_freehand.dart';
import 'package:solar_icons/solar_icons.dart';

import '../games/doodle.dart';
import '../net/room.dart';
import 'kit.dart';
import 'theme.dart';

/// A stroke ready to paint. [line] is its width when the path is a line, 0 when it is filled.
typedef Mark = ({int pen, Path path, double line});

/// Turns a stroke (1000 x 1000 space) into something to paint.
Mark markOf(List<int> s) {
  final size = s[1], pen = s[0];
  final pts = [for (var i = 2; i < s.length; i += 2) Offset(s[i].toDouble(), s[i + 1].toDouble())];
  if (size == Doodle.area) return (pen: pen, path: Path()..addPolygon(pts, true), line: 0);
  if (size > Doodle.even) return (pen: pen, path: Path()..addPolygon(pts, pts.length > 2), line: size - Doodle.even.toDouble());
  return (pen: pen, path: _brush(pts, size.toDouble()), line: 0);
}

/// The outline of a brush stroke, thin where the finger was quick.
Path _brush(List<Offset> at, double size) {
  if (at.length < 2 || at.every((p) => (p.dx - at[0].dx).abs() + (p.dy - at[0].dy).abs() < 3)) {
    return Path()..addOval(Rect.fromCircle(center: at[0], radius: size / 2));
  }
  final pts = [for (final p in at) PointVector(p.dx, p.dy)];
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

void _paintMark(Canvas c, Mark m) {
  final p = Paint()..color = m.pen == Doodle.eraser ? C.paper : C.pens[m.pen];
  if (m.line > 0) {
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = m.line
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
  }
  c.drawPath(m.path, p);
}

enum Tool {
  pen('Brush', SolarIconsBold.pen),
  fill('Fill: draw around what gets the colour', SolarIconsBold.waterdrop),
  line('Straight line', SolarIconsBold.ruler),
  circle('Circle', SolarIconsBold.record),
  box('Box', SolarIconsBold.stop),
  eraser('Eraser', SolarIconsBold.eraser);

  const Tool(this.label, this.icon);
  final String label;
  final IconData icon;
  bool get shape => this == line || this == circle || this == box;
}

/// A drawing in progress. Finished strokes and the live one repaint
/// separately, so a full canvas draws as fast as an empty one.
class Drawing {
  Drawing({this.onStroke, this.onUndo, this.onClear});
  final void Function(List<int>)? onStroke;
  final VoidCallback? onUndo, onClear;

  final List<List<int>> strokes = [], _undone = [];
  final List<Mark> _marks = [];
  final done = ValueNotifier(0), live = ValueNotifier(0), tools = ValueNotifier(0);

  /// The finger is down.
  final drawing = ValueNotifier(false);
  List<int>? _now;
  Offset _from = Offset.zero;
  int pen = 0, size = 16;
  Tool tool = Tool.pen;

  int get _points => strokes.fold(0, (n, s) => n + s.length);
  bool get canRedo => _undone.isNotEmpty;

  void load(Strokes s) {
    strokes
      ..clear()
      ..addAll(s);
    _marks
      ..clear()
      ..addAll(s.map(markOf));
    done.value++;
  }

  static int _x(double v) => v.round().clamp(0, 1000);
  static int _y(double v) => v.round().clamp(0, 2400);

  void down(Offset p) {
    if (strokes.length >= Doodle.maxStrokes || _points > Doodle.maxPoints - 200) return toast('Canvas is full. Undo a little');
    _from = p;
    drawing.value = true;
    final width = switch (tool) {
      Tool.fill => Doodle.area,
      Tool.pen || Tool.eraser => size,
      _ => Doodle.even + size,
    };
    _now = [tool == Tool.eraser ? Doodle.eraser : pen, width, _x(p.dx), _y(p.dy)];
    live.value++;
  }

  void move(Offset p) {
    final s = _now;
    if (s == null) return;
    if (tool.shape) {
      _now = [s[0], s[1], ..._shape(p)];
      live.value++;
      return;
    }
    final x = _x(p.dx), y = _y(p.dy);
    // Tiny moves add data, not detail.
    if ((x - s[s.length - 2]).abs() + (y - s.last).abs() < 5) return;
    s
      ..add(x)
      ..add(y);
    live.value++;
    if (s.length > (tool == Tool.fill ? 3900 : 1500)) {
      up();
      down(p);
    }
  }

  /// From where the finger went down to where it is now.
  List<int> _shape(Offset to) {
    final box = Rect.fromPoints(_from, to);
    return [
      for (final p in switch (tool) {
        Tool.line => [_from, to],
        Tool.box => [box.topLeft, box.topRight, box.bottomRight, box.bottomLeft],
        _ => [for (var i = 0; i < 40; i++) box.center + Offset(cos(i * pi / 20) * box.width / 2, sin(i * pi / 20) * box.height / 2)],
      }) ...[_x(p.dx), _y(p.dy)],
    ];
  }

  void up() {
    final s = _now;
    drawing.value = false;
    if (s == null) return;
    _now = null;
    live.value++;
    if (s.length == 4) {
      // A tap with a shape is nothing. With the brush it is a dot.
      if (tool.shape || tool == Tool.fill) return;
      s.addAll([s[2], s[3]]);
    }
    _undone.clear();
    _add(s);
  }

  void _add(List<int> s) {
    strokes.add(s);
    _marks.add(markOf(s));
    done.value++;
    tools.value++;
    onStroke?.call(s);
  }

  void undo() {
    if (strokes.isEmpty) return;
    _undone.add(strokes.removeLast());
    _marks.removeLast();
    done.value++;
    tools.value++;
    onUndo?.call();
  }

  void redo() => _undone.isEmpty ? null : _add(_undone.removeLast());

  void clear() {
    strokes.clear();
    _undone.clear();
    _marks.clear();
    _now = null;
    done.value++;
    live.value++;
    tools.value++;
    onClear?.call();
  }

  void pick({int? pen, int? size, Tool? tool}) {
    this.pen = pen ?? this.pen;
    this.size = size ?? this.size;
    // A colour is for drawing, so it puts the eraser down.
    this.tool = tool ?? (pen != null && this.tool == Tool.eraser ? Tool.pen : this.tool);
    tools.value++;
  }

  void dispose() {
    done.dispose();
    live.dispose();
    tools.dispose();
    drawing.dispose();
  }
}

void _draw(Canvas c, Size size, Iterable<Mark> items) {
  c.clipRect(Offset.zero & size);
  c.scale(size.width / 1000);
  for (final m in items) {
    _paintMark(c, m);
  }
}

class _Done extends CustomPainter {
  _Done(this.ink) : super(repaint: ink.done);
  final Drawing ink;
  @override
  void paint(Canvas c, Size s) => _draw(c, s, ink._marks);
  @override
  bool shouldRepaint(_Done o) => o.ink != ink;
}

class _Live extends CustomPainter {
  _Live(this.ink) : super(repaint: ink.live);
  final Drawing ink;
  @override
  void paint(Canvas c, Size s) => _draw(c, s, [if (ink._now case final n?) markOf(n)]);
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

/// Colours, tools, how thick, and the way back.
class InkTools extends StatelessWidget {
  const InkTools(this.ink, {super.key});
  final Drawing ink;

  /// Eight colours in one row. The one in use opens into its three shades, the plain one in the middle.
  static const _families = [
    ('Black', [9, 0, 14]),
    ('Red', [16, 1, 17]),
    ('Yellow', [11, 2, 18]),
    ('Green', [12, 3, 19]),
    ('Blue', [8, 4, 15]),
    ('Violet', [20, 6, 21]),
    ('Pink', [13, 5, 22]),
    ('Brown', [10, 7, 23]),
  ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ink.tools,
    builder: (_, _, _) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 42,
          child: LayoutBuilder(
            builder: (_, b) {
              final w = b.maxWidth / (_families.length + 2);
              return Row(children: [for (final (name, shades) in _families) _family(name, shades, w)]);
            },
          ),
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (_, b) {
            final side = min(42.0, b.maxWidth / Tool.values.length - 4);
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final t in Tool.values)
                  Semantics(
                    selected: ink.tool == t,
                    child: Dot(
                      t.icon,
                      t.label,
                      size: side,
                      bg: ink.tool == t ? C.ink : C.paper,
                      fg: ink.tool == t ? C.paper : C.ink,
                      onTap: () => ink.pick(tool: t),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            SizedBox(
              width: 38,
              height: 38,
              child: Center(
                child: Container(
                  width: 4 + ink.size * .36,
                  height: 4 + ink.size * .36,
                  decoration: BoxDecoration(
                    color: ink.tool == Tool.eraser ? C.paper : C.pens[ink.pen],
                    shape: BoxShape.circle,
                    border: Border.all(color: C.line, width: 1.5),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Slider(
                value: ink.size.toDouble(),
                min: 6,
                max: 90,
                activeColor: C.ink,
                inactiveColor: C.line,
                label: 'How thick',
                onChanged: (v) => ink.pick(size: v.round()),
              ),
            ),
            Dot(SolarIconsBold.undoLeft, 'Undo', size: 38, bg: C.paper, fg: ink.strokes.isEmpty ? C.line : C.ink, onTap: ink.undo),
            const SizedBox(width: 6),
            Dot(SolarIconsBold.undoRight, 'Redo', size: 38, bg: C.paper, fg: ink.canRedo ? C.ink : C.line, onTap: ink.redo),
            const SizedBox(width: 6),
            Dot(SolarIconsBold.trashBinMinimalistic, 'Clear', size: 38, bg: C.paper, onTap: ink.clear),
          ],
        ),
      ],
    ),
  );

  Widget _family(String name, List<int> shades, double w) {
    final open = shades.contains(ink.pen);
    return AnimatedContainer(
      duration: Ease.base,
      curve: Ease.out,
      width: open ? w * 3 : w,
      height: 38,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: open ? C.mist : C.paper, borderRadius: BorderRadius.circular(19)),
      child: OverflowBox(
        maxWidth: w * 3,
        child: Row(
          children: [
            for (final (i, pen) in shades.indexed)
              if (open || i == 1)
                _colour(pen, pen == 9 ? 'White' : (pen == 14 ? 'Grey' : '${const ['Light ', '', 'Dark '][i]}$name'), w, half: !open && pen == 0)
              else
                SizedBox(width: w),
          ],
        ),
      ),
    );
  }

  /// [half]: black stands for white too while its shades are closed.
  Widget _colour(int i, String label, double w, {required bool half}) {
    final on = ink.pen == i && ink.tool != Tool.eraser, d = min(on ? 33.0 : 26.0, on ? w : w - 6);
    return Semantics(
      selected: on,
      child: Tap(
        onTap: () => ink.pick(pen: i),
        label: label,
        scale: .88,
        child: SizedBox(
          width: w,
          height: 38,
          child: Center(
            child: AnimatedContainer(
              duration: Ease.fast,
              curve: Ease.out,
              width: d,
              height: d,
              decoration: BoxDecoration(
                color: half ? null : C.pens[i],
                gradient: half
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [C.paper, C.paper, C.ink, C.ink],
                        stops: [0, .5, .5, 1],
                      )
                    : null,
                shape: BoxShape.circle,
                border: Border.all(color: half || i == 9 && !on ? C.line : C.paper, width: on ? 3 : 2),
                boxShadow: [if (on) const BoxShadow(color: Color(0x66000000), blurRadius: 6)],
              ),
            ),
          ),
        ),
      ),
    );
  }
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
  late List<Mark> _items = _build();

  List<Mark> _build() => [for (final s in widget.strokes) markOf(s)];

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
  final List<Mark> items;
  final Animation<double> t;

  @override
  void paint(Canvas c, Size s) {
    if (items.isEmpty) return;
    final shown = items.take((items.length * t.value).ceil());
    c.clipRect(Offset.zero & s);
    // Phones have different shapes, so a drawing is centred and scaled to fit.
    final box = items.map((m) => m.path.getBounds().inflate(m.line / 2)).reduce((a, b) => a.expandToInclude(b)).inflate(40);
    final k = min(s.width / max(box.width, 620), s.height / max(box.height, 620));
    c
      ..translate(s.width / 2 - box.center.dx * k, s.height / 2 - box.center.dy * k)
      ..scale(k);
    for (final m in shown) {
      _paintMark(c, m);
    }
  }

  @override
  bool shouldRepaint(_SketchPainter o) => o.items != items;
}
