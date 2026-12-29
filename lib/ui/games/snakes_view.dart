import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/game.dart';
import '../../games/snakes.dart';
import '../../net/room.dart';
import '../buddy.dart';
import '../die.dart';
import '../game_screen.dart';
import '../kit.dart';
import '../more.dart';
import '../player_card.dart';
import '../theme.dart';

/// Middle of a square, on a board of 10 by 10. 0 is right below the first one.
Offset _spot(int n) {
  if (n == 0) return const Offset(.6, 10.8);
  final (x, y) = Snakes.spot(n);
  return Offset(x + .5, 9.5 - y);
}

/// Body and marks of each snake.
const _skins = [
  (Color(0xFFF7508F), Color(0xFFFFD3E3)),
  (Color(0xFF22B573), Color(0xFFFFE36B)),
  (Color(0xFF8B63F5), Color(0xFFCDF25C)),
  (Color(0xFFFF6040), Color(0xFFFFD66B)),
  (Color(0xFF1C9BF0), Color(0xFFC4F1FF)),
  (Color(0xFFFFA51F), Color(0xFF8A3FFC)),
  (Color(0xFF12B5A6), Color(0xFFFF8FBC)),
  (Color(0xFF3F4EDB), Color(0xFFFFC02E)),
];

/// A colour for each player that nobody else at the table has.
Map<String, Color> snakeColors(MatchView m, Room room) {
  final out = <String, Color>{};
  for (final id in m.all) {
    final own = lookColor(room.player(id)?.look ?? const [0, 0, 0, 0, 0]);
    // The light ones get a darker shade, so white numbers can be read on them.
    out[id] = [own, ...C.looks].map((c) => c.computeLuminance() > .45 ? C.deep(c, .3) : c).firstWhere((c) => !out.containsValue(c), orElse: () => own);
  }
  return out;
}

/// Who stands where, in one slim row: a face and the square, in the colour of the token.
class SnakeSeats extends StatelessWidget {
  const SnakeSeats(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;

  @override
  Widget build(BuildContext context) {
    final at = (m.g?['at'] as Map?)?.cast<String, int>() ?? const {}, colors = snakeColors(m, room);
    final turn = m.phase == Phase.play ? m.g!['turn'] : null;
    return SizedBox(
      height: 42,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 6,
        children: [
          for (final id in m.all)
            Flexible(
              child: Tap(
                label: '${nameOf(room, id)} on ${at[id] ?? 0}${turn == id ? ', playing now' : ''}',
                onTap: () {
                  final p = id == room.me.id ? room.me : room.player(id);
                  if (p != null) showPlayer(context, p);
                },
                child: AnimatedContainer(
                  duration: Ease.base,
                  constraints: const BoxConstraints(maxWidth: 96),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: turn == id ? C.paper : const Color(0x66FFFFFF),
                    borderRadius: BorderRadius.circular(21),
                    border: Border.all(color: turn == id ? colors[id]! : const Color(0x00FFFFFF), width: 2),
                  ),
                  child: Opacity(
                    opacity: m.seats.contains(id) && (room.player(id)?.online ?? false) ? 1 : .4,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          Buddy(room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: 32, alive: false),
                          const SizedBox(width: 5),
                          Container(
                            constraints: const BoxConstraints(minWidth: 30),
                            height: 21,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(color: colors[id], borderRadius: BorderRadius.circular(11)),
                            child: at[id] == 0
                                ? const Icon(SolarIconsBold.lock, size: 13, color: C.paper)
                                : Text('${at[id] ?? 0}', style: T.count(16, color: C.paper)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

typedef _Walk = ({String id, int from, int to, int end});

class SnakesView extends StatefulWidget {
  const SnakesView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;
  @override
  State<SnakesView> createState() => _SnakesViewState();
}

class _SnakesViewState extends State<SnakesView> with TickerProviderStateMixin {
  // These are the game, not decoration: they keep their time when the phone turns animations off.
  late final _throw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: Dice.throwMs),
    animationBehavior: AnimationBehavior.preserve,
    value: 1,
  )..addListener(_onThrow);
  late final _walk = AnimationController(vsync: this, value: 1, animationBehavior: AnimationBehavior.preserve)
    ..addListener(_onWalk)
    ..addStatusListener((s) => s.isCompleted && mounted ? setState(() {}) : null);

  /// Runs only while this phone has to roll.
  late final _beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  /// One snake after another puts its tongue out.
  late final _lick = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  Timer? _licks;
  int _who = 0;

  late final List<_Snake> _snakes = [for (final (i, s) in (_g['snakes'] as List).indexed) _Snake((s as List)[0] as int, s[1] as int, i)];
  late final List<(int, int)> _ladders = [for (final l in _g['ladders'] as List) ((l as List)[0] as int, l[1] as int)];

  _Walk? _go;
  int _was = 1, _hop = 0;
  Map<String, Color> _colors = const {};
  bool _shown = true, _turned = false;

  Json get _g => widget.m.g!;
  String get _me => widget.room.me.id;
  int get _die => _g['die'] as int? ?? 1;
  bool get _mine => isMyTurn(widget.m, widget.room);

  @override
  void initState() {
    super.initState();
    Calm.on.addListener(_pulse);
    _pulse();
    _licks = Timer.periodic(const Duration(milliseconds: 1700), (_) {
      if (Calm.on.value || !TickerMode.valuesOf(context).enabled) return;
      _who = (_who + 3) % _snakes.length;
      _lick.forward(from: 0);
    });
  }

  @override
  void didUpdateWidget(SnakesView old) {
    super.didUpdateWidget(old);
    final was = old.m.g!, last = _g['last'] as Map?;
    if (was['rolls'] != _g['rolls']) {
      _was = was['die'] as int? ?? 1;
      _shown = false;
      Sound.play('dice');
      if (_mine) Buzz.solid();
      _throw.forward(from: 0);
    }
    if (was['moves'] != _g['moves'] && last != null) {
      final w = _go = (id: last['p'] as String, from: last['from'] as int, to: last['to'] as int, end: last['end'] as int);
      _hop = 0;
      _turned = false;
      _walk
        ..duration = Duration(milliseconds: Snakes.walkMs(w.from, w.to, w.end))
        ..forward(from: 0);
    }
    _pulse();
  }

  void _pulse() {
    final on = _mine && _g['step'] == 'roll' && !Calm.on.value;
    if (on == _beat.isAnimating) return;
    on ? _beat.repeat() : _beat.value = 0;
  }

  void _onThrow() {
    if (_shown || _throw.value < Dice.landMs / Dice.throwMs) return;
    setState(() => _shown = true);
    if (_g['stuck'] == 'six' && _mine) Sound.own('any', after: 250, secs: 5);
    if (_die == 6 && _g['stuck'] == null) Sound.play('star', .5);
  }

  /// Milliseconds into the walk, and into the bite or the climb after it.
  double get _ms => _walk.value * (_walk.duration?.inMilliseconds ?? 0);
  double get _after => _go == null ? 0 : _ms - (_go!.to - _go!.from) * Snakes.hopMs;

  void _onWalk() {
    final w = _go;
    if (w == null) return;
    final mine = w.id == _me;
    for (; _hop < min(_ms ~/ Snakes.hopMs, w.to - w.from); _hop++) {
      Sound.play('hop${_hop % 6 + 1}');
      if (mine) Buzz.light();
    }
    if (_turned || _hop < w.to - w.from) return;
    _turned = true;
    if (w.end < w.to) {
      Sound.play('bite');
      if (mine) Buzz.bad();
      // Yours hurts, theirs is a laugh.
      Sound.own(mine && w.to.isEven ? 'lose' : 'safe', after: 420, secs: 5);
    } else if (w.end > w.to) {
      Sound.play('climb');
      if (mine && w.end - w.to >= 20) Sound.own('win', after: 700, secs: 4);
    }
    setState(() {});
  }

  @override
  void dispose() {
    Calm.on.removeListener(_pulse);
    _licks?.cancel();
    _throw.dispose();
    _walk.dispose();
    _beat.dispose();
    _lick.dispose();
    super.dispose();
  }

  /// The snake that is biting right now.
  _Snake? get _biter {
    final w = _go;
    if (w == null || !_walk.isAnimating || !_turned || w.end >= w.to) return null;
    return _snakes.where((s) => s.head == w.to).firstOrNull;
  }

  /// Where the walking player is, how high, and how big: a snake swallows it and lets it out at the tail.
  (Offset, double, double) _place(_Walk w) {
    final ms = _ms, after = _after, calm = Calm.on.value ? .4 : 1.0;
    if (after < 0) {
      final k = ms ~/ Snakes.hopMs, f = ms / Snakes.hopMs - k;
      return (Offset.lerp(_spot(w.from + k), _spot(w.from + k + 1), Curves.easeInOut.transform(f))!, sin(f * pi) * .42 * calm, 1);
    }
    if (w.end == w.to || !_walk.isAnimating) return (_spot(w.end), 0, 1);
    if (w.end > w.to) {
      final f = (after / Snakes.climbMs).clamp(0.0, 1.0), t = Ease.inOut.transform(f);
      return (Offset.lerp(_spot(w.to), _spot(w.end), t)!, (sin(f * pi * 8).abs() * .12 + sin(f * pi) * .1) * calm, 1 + sin(f * pi) * .1);
    }
    if (after < 340) return (_spot(w.to), 0, 1 - Curves.easeInBack.transform(((after - 150) / 190).clamp(0.0, 1.0)).clamp(0.0, 1.0));
    if (after < _outAt) return (_spot(w.end), 0, 0);
    final f = ((after - _outAt) / (Snakes.biteMs - _outAt)).clamp(0.0, 1.0);
    return (_spot(w.end), sin(f * pi) * .5 * calm, Ease.pop.transform(f));
  }

  static const _outAt = 1500.0;

  String _words() {
    final who = nameOf(widget.room, _g['turn'] as String), w = _go;
    if (widget.m.phase != Phase.play) return 'Round over';
    if (!_shown) return _mine ? 'Rolling' : '$who rolls';
    if (_g['step'] == 'busy') {
      if (_g['stuck'] == 'six') return 'Three sixes, turn gone';
      if (_g['stuck'] == 'out') return '$who got $_die, still out';
      if (_g['stuck'] == 'far') return 'Needs ${Snakes.top - ((_g['at'] as Map)[_g['turn']] as int)}, got $_die';
      if (_turned && _walk.isAnimating && w != null && w.end < w.to) return 'Bitten! Down to ${w.end}';
      if (_turned && _walk.isAnimating && w != null && w.end > w.to) return 'Up to ${w.end}!';
      return '$who got $_die';
    }
    if (!_mine) return '$who rolls';
    return _g['again'] == true ? 'Roll again!' : 'Tap to roll';
  }

  /// A face in the player's colour, and under it the square it stands on.
  Widget _token(String id, double size, {required bool up}) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: C.paper,
      border: Border.all(color: _colors[id] ?? C.ink, width: up ? 3 : 2.2),
      boxShadow: [BoxShadow(color: up ? const Color(0x992A2550) : const Color(0x4D2A2550), blurRadius: up ? 7 : 4, offset: const Offset(0, 2))],
    ),
    child: Buddy(
      widget.room.player(id)?.look ?? const [0, 0, 0, 0, 0],
      size: size,
      alive: false,
      mood: widget.m.winners?.contains(id) ?? false ? Mood.cheer : Mood.happy,
    ),
  );

  Widget _tag(String id, int n, double cell) => Center(
    child: Container(
      height: cell * .4,
      constraints: BoxConstraints(minWidth: cell * .5),
      padding: EdgeInsets.symmetric(horizontal: cell * .09),
      decoration: BoxDecoration(
        color: _colors[id],
        borderRadius: BorderRadius.circular(cell * .2),
        border: Border.all(color: C.paper, width: 1.2),
      ),
      child: FittedBox(
        child: Text('$n', style: T.count(15, color: C.paper)),
      ),
    ),
  );

  /// The square under a walking player.
  int _under(_Walk w) {
    if (_after < 0) return min(w.to, w.from + (_ms / Snakes.hopMs).round());
    return w.end < w.to ? (_after < _outAt ? w.to : w.end) : (_after > Snakes.climbMs / 2 ? w.end : w.to);
  }

  String _note() {
    final at = (_g['at'] as Map)[_g['turn']] as int, w = _go;
    if (_g['step'] == 'busy' && _shown && _g['stuck'] == null) {
      return w == null || !_walk.isAnimating ? '' : '${w.from} to ${w.to}${w.end == w.to ? '' : ', then ${w.end}'}';
    }
    if (at == 0) return '1 or 6 to start';
    return at >= 94 ? 'On $at, needs ${Snakes.top - at}' : 'On $at';
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m, turn = _g['turn'] as String, at = (_g['at'] as Map).cast<String, int>();
    final canRoll = _mine && _g['step'] == 'roll', walker = _walk.isAnimating ? _go?.id : null, biter = _biter;
    _colors = snakeColors(m, widget.room);
    final color = _colors[turn] ?? C.ink;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: AspectRatio(
            aspectRatio: 1,
            child: Shake(
              on: biter != null && _go!.id == _me,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: lit(C.paper, radius: 24, depth: 6),
                child: LayoutBuilder(
                  builder: (_, b) {
                    final cell = b.maxWidth / 10, big = cell * .92;
                    // Those who share a square stand around its middle, a little smaller.
                    (Offset, double) beside(String id) {
                      final all = [
                        for (final e in at.entries)
                          if (e.value == at[id] && e.key != walker) e.key,
                      ];
                      // Not in yet: side by side below the board.
                      if (at[id] == 0) return (Offset(all.indexOf(id) * .85, 0), cell * .76);
                      if (all.length < 2) return (Offset.zero, big);
                      return (Offset.fromDirection(all.indexOf(id) * 2 * pi / all.length - pi, .27), cell * .68);
                    }

                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(child: CustomPaint(painter: _Board(_snakes, _ladders, biter))),
                        ),
                        Positioned.fill(
                          child: RepaintBoundary(child: CustomPaint(painter: _Tongue(_lick, () => _snakes[_who] == _biter ? null : _snakes[_who]))),
                        ),
                        for (final MapEntry(key: id, value: n) in at.entries)
                          if (id != walker)
                            if (beside(id) case (final by, final size))
                              AnimatedPositioned(
                                key: ValueKey(id),
                                duration: Ease.fast,
                                left: (_spot(n) + by).dx * cell - size / 2,
                                top: (_spot(n) + by).dy * cell - size / 2,
                                width: size,
                                height: size,
                                child: Semantics(
                                  label: '${nameOf(widget.room, id)} on $n',
                                  child: RepaintBoundary(
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Positioned.fill(child: _token(id, size, up: id == turn && m.phase == Phase.play)),
                                        // One number is enough for all on the same square.
                                        if (by == Offset.zero && n > 0) Positioned(left: -cell, right: -cell, bottom: -cell * .16, child: _tag(id, n, cell)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                        if (biter != null)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: RepaintBoundary(child: CustomPaint(painter: _Bite(_walk, biter, () => _after))),
                            ),
                          ),
                        if (walker != null)
                          Positioned(
                            left: -big / 2,
                            top: -big / 2,
                            width: big,
                            height: big,
                            child: AnimatedBuilder(
                              animation: _walk,
                              child: RepaintBoundary(child: _token(walker, big, up: true)),
                              builder: (_, child) {
                                final (o, lift, scale) = _place(_go!);
                                return Transform.translate(
                                  offset: Offset(o.dx, o.dy - lift) * cell,
                                  child: Transform.scale(
                                    scale: max(0, scale),
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Positioned.fill(child: child!),
                                        // It counts along over the head.
                                        Positioned(left: -cell, right: -cell, top: -cell * .42, child: _tag(walker, _under(_go!), cell * 1.25)),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        AnimatedContainer(duration: Ease.base, curve: Ease.out, height: (Dock.fits(context) ? 18 : 10) + (at.values.contains(0) ? 34 : 0)),
        DicePad(
          _throw,
          _beat,
          from: _was,
          to: _die,
          seed: _g['rolls'] as int,
          color: color,
          full: canRoll || (_mine && !_shown),
          text: _words(),
          look: widget.room.player(turn)?.look ?? const [0, 0, 0, 0, 0],
          note: _note(),
          onRoll: canRoll ? () => widget.room.act({'roll': true}) : null,
        ),
      ],
    );
  }
}

/// One snake: a wavy line from its head to its tail, in squares.
class _Snake {
  _Snake(this.head, this.tail, this.i);
  final int head, tail, i;

  Color get skin => _skins[i % _skins.length].$1;
  Color get mark => _skins[i % _skins.length].$2;

  static const _n = 44;

  late final Offset _a = _spot(head), _b = _spot(tail);
  late final double _long = (_b - _a).distance;
  late final Offset _along = (_b - _a) / _long, _side = Offset(-_along.dy, _along.dx);
  late final double _waves = max(1, (_long / 2.3).round()) * pi * (i.isEven ? 1 : -1);

  /// [sway] moves the waves along the body.
  List<Offset> line([double sway = 0]) => [
    for (var k = 0; k <= _n; k++)
      () {
        final t = k / _n, hold = sin(t * pi);
        return _a + _along * (_long * t) + _side * (sin(t * _waves * 2 + sway) * (.26 + min(_long, 7) * .025) * pow(hold, .7));
      }(),
  ];

  late final List<Offset> rest = line();

  static Offset _dir(List<Offset> l, int k) {
    final d = l[min(k + 1, l.length - 1)] - l[max(k - 1, 0)];
    return d / max(d.distance, .0001);
  }

  /// The body as one shape. [lump] is how far along the swallowed one is, 0..1.
  static double _wide(double t, double? lump) {
    final body = t < .08 ? .15 + t * .6 : .2 * (1 - pow(max(0, t - .3) / .7, 2.2) * .82);
    return body + (lump == null ? 0 : .19 * exp(-pow((t - lump) * 11, 2)));
  }

  void paint(Canvas c, {List<Offset>? body, double? lump, double open = 0, bool tongue = false}) {
    final l = body ?? rest, left = <Offset>[], right = <Offset>[];
    for (var k = 0; k <= _n; k++) {
      final d = _dir(l, k), o = Offset(-d.dy, d.dx) * _wide(k / _n, lump);
      left.add(l[k] + o);
      right.add(l[k] - o);
    }
    final shape = Path()..addPolygon([...left, ...right.reversed], true);
    c
      ..drawPath(shape.shift(const Offset(.03, .1)), Paint()..color = const Color(0x382A2550))
      ..drawPath(shape, Paint()..color = skin)
      ..drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = .045
          ..color = C.deep(skin, .3),
      );
    final pen = Paint()
      ..color = mark
      ..strokeCap = StrokeCap.round;
    for (var k = 5; k < _n - 3; k += 3) {
      final w = _wide(k / _n, lump), d = _dir(l, k), n = Offset(-d.dy, d.dx);
      switch (i % 3) {
        case 0:
          c.drawLine(l[k] + n * w * .62, l[k] - n * w * .62, pen..strokeWidth = .1);
        case 1:
          c.drawCircle(l[k], w * .48, pen);
        default:
          c.drawPath(Path()..addPolygon([l[k] + d * .15, l[k] + n * w * .6, l[k] - d * .15, l[k] - n * w * .6], true), pen);
      }
    }
    // Light from the top left along the whole back.
    final shine = Path()..moveTo((l[4].dx + left[4].dx) / 2, (l[4].dy + left[4].dy) / 2);
    for (var k = 5; k < _n - 6; k++) {
      final o = Offset.lerp(l[k], _along.dx > 0 ? right[k] : left[k], .62)!;
      k == 5 ? shine.moveTo(o.dx, o.dy) : shine.lineTo(o.dx, o.dy);
    }
    c.drawPath(
      shine,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = .05
        ..color = const Color(0x73FFFFFF),
    );
    _head(c, l, open);
    if (tongue) lick(c, 1);
  }

  /// Turns the canvas so that the snake looks to the right.
  void _face(Canvas c, List<Offset> l, void Function() draw) {
    final d = l[0] - l[4];
    c
      ..save()
      ..translate(l[0].dx, l[0].dy)
      ..rotate(atan2(d.dy, d.dx));
    draw();
    c.restore();
  }

  void _head(Canvas c, List<Offset> l, double open) => _face(c, l, () {
    final big = 1 + open * .35, edge = Paint()..color = C.deep(skin, .3), fill = Paint()..color = skin;
    c.scale(big);
    Rect oval(double grow) => Rect.fromCenter(center: const Offset(.05, 0), width: .74 + grow, height: .6 + grow);
    c
      ..drawOval(oval(.05).shift(const Offset(0, .06)), Paint()..color = const Color(0x332A2550))
      ..drawOval(oval(.05), edge)
      ..drawOval(oval(0), fill)
      ..drawOval(Rect.fromCenter(center: const Offset(-.02, -.12), width: .4, height: .16), Paint()..color = const Color(0x40FFFFFF));
    if (open > 0) {
      c
        ..drawOval(Rect.fromCenter(center: const Offset(.22, 0), width: .42 * open, height: .5 * open), Paint()..color = const Color(0xFF6B1024))
        ..drawOval(Rect.fromCenter(center: const Offset(.2, 0), width: .22 * open, height: .26 * open), Paint()..color = const Color(0xFFFF6B88));
    }
    for (final s in const [-1.0, 1.0]) {
      final e = Offset(.02 - open * .12, s * .17);
      c
        ..drawCircle(e, .125, Paint()..color = C.paper)
        ..drawCircle(e + const Offset(.03, 0), .075, Paint()..color = C.ink)
        ..drawCircle(e + const Offset(.05, -.03), .025, Paint()..color = C.paper);
      if (open == 0) c.drawCircle(Offset(.34, s * .06), .02, edge);
    }
  });

  void lick(Canvas c, double out) => _face(c, rest, () {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = .05
      ..color = const Color(0xFFE5244B);
    final x = .42 + .22 * out;
    c.drawPath(
      Path()
        ..moveTo(.42, 0)
        ..lineTo(x, 0)
        ..moveTo(x + .1 * out, -.07 * out)
        ..lineTo(x, 0)
        ..lineTo(x + .1 * out, .07 * out),
      pen,
    );
  });
}

/// Squares, ladders and resting snakes. Painted once, and again only around a bite.
class _Board extends CustomPainter {
  _Board(this.snakes, this.ladders, this.away);
  final List<_Snake> snakes;
  final List<(int, int)> ladders;

  /// Painted by [_Bite] meanwhile.
  final _Snake? away;

  static const _tiles = [Color(0xFFFFE7A8), Color(0xFFFFD0DF), Color(0xFFCFE0FF), Color(0xFFC6F0D6), Color(0xFFE2D6FF)];

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 10);
    final p = Paint();
    for (var n = 1; n <= Snakes.top; n++) {
      final (x, y) = Snakes.spot(n);
      final o = _spot(n), end = n == Snakes.top;
      final color = end ? C.sun : _tiles[(x + y * 2) % 5];
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: .93, height: .93), const Radius.circular(.2));
      c
        ..drawRRect(r.shift(const Offset(0, .04)), p..color = C.deep(color, .16))
        ..drawRRect(r, p..color = color);
    }
    _crown(c, _spot(Snakes.top) + const Offset(.02, .08));
    for (final (a, b) in ladders) {
      _ladder(c, _spot(a), _spot(b));
    }
    // Over the ladders, so every square can be read.
    for (var n = 1; n <= Snakes.top; n++) {
      final (x, y) = Snakes.spot(n);
      _text(c, '$n', _spot(n) - const Offset(.41, .43), n == Snakes.top ? C.ink : C.deep(_tiles[(x + y * 2) % 5], .74));
    }
    for (final x in snakes) {
      if (x != away) x.paint(c);
    }
  }

  static final _numbers = <String, (TextPainter, TextPainter)>{};

  /// A number with a white edge around it.
  void _text(Canvas c, String text, Offset o, Color color) {
    // Laid out large and scaled down: tiny font sizes lose their shape.
    TextPainter lay(Paint? edge) {
      final style = T.body(100, weight: 800, color: color, height: 1);
      return TextPainter(
        text: TextSpan(
          text: text,
          style: edge == null
              ? style
              : TextStyle(fontFamily: style.fontFamily, fontSize: 100, height: 1, fontVariations: style.fontVariations, foreground: edge),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    }

    final (edge, fill) = _numbers['$text${color.toARGB32()}'] ??= (
      lay(
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 24
          ..color = const Color(0xE6FFFFFF),
      ),
      lay(null),
    );
    c
      ..save()
      ..translate(o.dx, o.dy)
      ..scale(.0034);
    edge.paint(c, Offset.zero);
    fill.paint(c, Offset.zero);
    c.restore();
  }

  void _crown(Canvas c, Offset o) => c.drawPath(
    Path()..addPolygon([
      for (final (x, y) in const [(-.26, .18), (-.3, -.14), (-.12, .0), (0.0, -.24), (.12, .0), (.3, -.14), (.26, .18)]) o + Offset(x, y),
    ], true),
    Paint()
      ..color = C.paper
      ..strokeJoin = StrokeJoin.round,
  );

  void _ladder(Canvas c, Offset a, Offset b) {
    final d = b - a, long = d.distance, u = d / long, n = Offset(-u.dy, u.dx) * .2;
    final from = a - u * .12, to = b + u * .12, rungs = max(2, (long / .42).round());
    void lines(Offset by, Color rail, Color rung, double grow) {
      final pen = Paint()
        ..strokeCap = StrokeCap.round
        ..color = rung
        ..strokeWidth = .085 + grow;
      for (var i = 1; i < rungs; i++) {
        final o = Offset.lerp(from, to, i / rungs)! + by;
        c.drawLine(o - n, o + n, pen);
      }
      pen
        ..color = rail
        ..strokeWidth = .115 + grow;
      c
        ..drawLine(from - n + by, to - n + by, pen)
        ..drawLine(from + n + by, to + n + by, pen);
    }

    lines(const Offset(.03, .09), const Color(0x302A2550), const Color(0x302A2550), 0);
    lines(Offset.zero, const Color(0xFF9A5A1E), const Color(0xFF9A5A1E), .045);
    lines(Offset.zero, const Color(0xFFE79A3C), const Color(0xFFFFC56B), 0);
  }

  @override
  bool shouldRepaint(_Board o) => o.away != away || o.snakes != snakes;
}

/// Only a tongue, so nothing else has to be painted again.
class _Tongue extends CustomPainter {
  _Tongue(this.t, this.who) : super(repaint: t);
  final Animation<double> t;
  final _Snake? Function() who;

  @override
  void paint(Canvas c, Size s) {
    if (t.value == 0 || t.value == 1) return;
    c.scale(s.width / 10);
    who()?.lick(c, sin(t.value * pi * 3).abs() * sin(t.value * pi));
  }

  @override
  bool shouldRepaint(_Tongue o) => false;
}

/// The bite: the mouth snaps, a lump travels down the wriggling body, and out it comes.
class _Bite extends CustomPainter {
  _Bite(this.t, this.snake, this.ms) : super(repaint: t);
  final Animation<double> t;
  final _Snake snake;
  final ValueGetter<double> ms;

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 10);
    final at = ms(), calm = Calm.on.value;
    final open = at < 230 ? Curves.easeOut.transform((at / 230).clamp(0, 1)) : 1 - Curves.easeIn.transform(((at - 230) / 110).clamp(0, 1));
    final f = ((at - 320) / (_SnakesViewState._outAt - 320)).clamp(0.0, 1.0), going = f > 0 && f < 1;
    // Starts and ends at rest, so the picture below takes over without a jump.
    final sway = calm ? 0.0 : 2 * pi * Curves.easeInOut.transform((at / Snakes.biteMs).clamp(0, 1)) * 2;
    snake.paint(c, body: snake.line(sway), lump: going ? .03 + .95 * Curves.easeInOutSine.transform(f) : null, open: max(0, open));
  }

  @override
  bool shouldRepaint(_Bite o) => o.snake != snake;
}
