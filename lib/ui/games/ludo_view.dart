import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/game.dart';
import '../../games/ludo.dart';
import '../../net/room.dart';
import '../buddy.dart';
import '../game_screen.dart';
import '../kit.dart';
import '../more.dart';
import '../theme.dart';

const _names = ['red', 'green', 'yellow', 'blue'];

/// The board is 15 x 15 squares. Everyone sees their own corner at the bottom
/// left: [v] below is a corner as seen here, clockwise from there.
Offset _turned(Offset p, int v) {
  for (var i = 0; i < v; i++) {
    p = Offset(15 - p.dy, p.dx);
  }
  return p;
}

/// The first quarter of the track, from a start square to the next one.
const _quarter = [(6, 13), (6, 12), (6, 11), (6, 10), (6, 9), (5, 8), (4, 8), (3, 8), (2, 8), (1, 8), (0, 8), (0, 7), (0, 6)];

/// Middle of the square where piece [i] of corner [v] stands after [at] steps.
Offset _spot(int v, int at, int i) {
  if (at == Ludo.yard) return _turned(Offset(3 + const [-1.42, 1.42, 1.42, -1.42][i], 12 + const [-1.42, -1.42, 1.42, 1.42][i]), v);
  if (at == Ludo.home) return _turned(const Offset(7.5, 8.52), v);
  if (at > 50) return _turned(Offset(7.5, 13.5 - (at - 51)), v);
  final (x, y) = _quarter[at % 13];
  return _turned(Offset(x + .5, y + .5), v + at ~/ 13);
}

/// A piece on its way, and whoever it sends back.
class _Walk {
  _Walk(this.id, this.i, this.from, this.to, this.cut);
  final String id;
  final int i, from, to;
  final List<(String, int, int)> cut;

  int get hops => from == Ludo.yard ? 1 : to - from;
  int get hopMs => from == Ludo.yard ? Ludo.hopMs * 2 : Ludo.hopMs;
  int get land => hops * hopMs;
  int get total => Ludo.walkMs(from, to, cut: cut.isNotEmpty);
}

/// One token on the board. Everything that shares a square is one token, with a
/// slice for every colour.
class _Piece {
  _Piece(this.i, this.at, this.parts, {this.lift = 0, this.scale = 1, this.can = false, this.top = false});
  int i;
  final Offset at;

  /// (corner, how many)
  final List<(int, int)> parts;
  double scale, lift;
  bool can;
  final bool top;

  int get count => parts.fold(0, (n, p) => n + p.$2);
}

class LudoView extends StatefulWidget {
  const LudoView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;
  @override
  State<LudoView> createState() => _LudoViewState();
}

class _LudoViewState extends State<LudoView> with TickerProviderStateMixin {
  static const _throwMs = 1240, _landMs = 820;

  /// Squares stay coloured this long after a walk, then have faded.
  static const _trailMs = 900;
  late final _throw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _throwMs),
    // The roll is the game, not decoration: it keeps its time when the phone turns animations off.
    animationBehavior: AnimationBehavior.preserve,
    value: 1,
  )..addListener(_onThrow);
  late final _walk = AnimationController(vsync: this, value: 1, animationBehavior: AnimationBehavior.preserve)..addListener(_onWalk);

  /// Runs only while this phone has something to tap.
  late final _beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  _Walk? _go;

  int _was = 1, _hop = 0;
  bool _shown = true, _hit = false;

  /// Counts up with every piece sent back, each worth a burst of confetti.
  int _party = 0;

  Json get _g => widget.m.g!;
  String get _me => widget.room.me.id;
  int get _die => _g['die'] as int? ?? 1;
  bool get _mine => isMyTurn(widget.m, widget.room);
  int? _corner(String id) => (_g['corner'] as Map)[id] as int?;
  int _seen(int corner) => (corner - (_corner(_me) ?? 0)) % 4;

  @override
  void initState() {
    super.initState();
    Calm.on.addListener(_pulse);
    _pulse();
  }

  @override
  void didUpdateWidget(LudoView old) {
    super.didUpdateWidget(old);
    final was = old.m.g!;
    if (was['rolls'] != _g['rolls']) {
      _was = was['die'] as int? ?? 1;
      _shown = false;
      Sound.play('dice');
      if (_mine) Buzz.solid();
      _throw.forward(from: 0);
    }
    final last = _g['last'] as Map?;
    if (was['moves'] != _g['moves'] && last != null) {
      _go = _Walk(last['p'] as String, last['i'] as int, last['from'] as int, last['to'] as int, [
        for (final c in last['cut'] as List)
          if (c case [final String s, final int k, final int at]) (s, k, at),
      ]);
      _hop = 0;
      _hit = false;
      _walk
        ..duration = Duration(milliseconds: _go!.total + _trailMs)
        ..forward(from: 0);
    }
    _pulse();
  }

  void _pulse() {
    final on = _mine && _g['step'] != 'busy' && !Calm.on.value;
    if (on == _beat.isAnimating) return;
    on ? _beat.repeat() : _beat.value = 0;
  }

  void _onThrow() {
    if (_shown || _throw.value < _landMs / _throwMs) return;
    setState(() => _shown = true);
    // A third six is bad luck worth a laugh.
    if (_g['stuck'] == 'six' && _mine) Sound.own('any', after: 250, secs: 5);
    if (_die != 6 || _g['stuck'] != null) return;
    Sound.play('star', .5);
    if (_mine) Sound.own('six', secs: 3);
  }

  /// Milliseconds into the last walk and its fading trail.
  double get _ms => _walk.value * ((_go?.total ?? 0) + _trailMs);

  void _onWalk() {
    final w = _go;
    if (w == null) return;
    final ms = _ms;
    for (; _hop < min(ms ~/ w.hopMs, w.hops); _hop++) {
      w.from == Ludo.yard ? Sound.play('out') : Sound.play('hop${_hop % 6 + 1}');
      if (w.id == _me) Buzz.light();
    }
    if (_hit || _hop < w.hops) return;
    _hit = true;
    final corner = _corner(w.id), mine = w.id == _me;
    if (w.cut.isNotEmpty) {
      final hurt = w.cut.any((c) => c.$1 == _me);
      Sound.play('cut');
      setState(() => _party++);
      if (hurt) Buzz.bad();
      // A clip made for this moment, else one of the win or lose clips.
      if ((hurt || mine) && !Sound.own('cut', after: 200, secs: 3)) Sound.own(hurt ? 'lose' : 'win', after: 200, secs: 5);
    } else if (w.to == Ludo.home) {
      Sound.play('home');
      // The last one home ends the round, which has its own clip.
      final done = (_g['at'] as Map)[w.id] as List?;
      if (mine && !done!.every((x) => x == Ludo.home) && !Sound.own('home', after: 300, secs: 5)) Sound.own('win', after: 300, secs: 5);
    } else if (w.from == Ludo.yard) {
      if (mine) Sound.own('out', after: 150, secs: 3);
    } else if (corner != null && Ludo.stars.contains(Ludo.square(corner, w.to))) {
      Sound.play('star', .5);
      if (mine) Sound.own('safe', after: 250, secs: 5);
    }
  }

  @override
  void dispose() {
    Calm.on.removeListener(_pulse);
    _throw.dispose();
    _walk.dispose();
    _beat.dispose();
    super.dispose();
  }

  /// Once the die lies still, all pieces of whoever threw it hop once: here they are.
  /// While you choose, the ones that can move keep hopping.
  double _bounce(String id, bool can) {
    final f = (_throw.value * _throwMs - _landMs) / (_throwMs - _landMs);
    if (_throw.isAnimating && f > 0 && id == _g['turn']) return sin(f * pi) * (Calm.on.value ? .4 : .9);
    if (Calm.on.value) return can ? .6 : 0;
    return can && _beat.value < .4 ? sin(_beat.value / .4 * pi) * .8 : 0;
  }

  /// Every token where it is right now, moving ones last.
  List<_Piece> _pieces() {
    final at = _g['at'] as Map, can = _mine && _shown ? (_g['can'] as List).cast<int>() : const <int>[];
    final ms = _ms, w = _walk.isAnimating && _go != null && ms < _go!.total ? _go : null, calm = Calm.on.value;
    final out = <_Piece>[], resting = <Offset, _Piece>{};
    for (final MapEntry(key: String id, value: List all) in at.entries.map((e) => MapEntry(e.key as String, e.value as List))) {
      final corner = _corner(id);
      if (corner == null) continue;
      final v = _seen(corner);
      for (final (i, x) in all.cast<int>().indexed) {
        if (w != null && w.id == id && w.i == i && ms < w.land) {
          final k = ms ~/ w.hopMs, f = ms / w.hopMs - k;
          Offset step(int n) => _spot(v, w.from == Ludo.yard ? (n == 0 ? Ludo.yard : 0) : w.from + n, i);
          out.add(_Piece(i, Offset.lerp(step(k), step(k + 1), Curves.easeInOut.transform(f))!, [(corner, 1)], lift: sin(f * pi) * (calm ? .4 : 1), top: true));
          continue;
        }
        final hit = w?.cut.where((c) => c.$1 == id && c.$2 == i).firstOrNull;
        if (w != null && hit != null && ms >= w.land) {
          final f = Ease.inOut.transform(((ms - w.land) / Ludo.cutMs).clamp(0.0, 1.0));
          out.add(_Piece(i, Offset.lerp(_spot(v, hit.$3, i), _spot(v, Ludo.yard, i), f)!, [(corner, 1)], lift: sin(f * pi) * (calm ? .8 : 2), top: true));
          continue;
        }
        final stands = hit?.$3 ?? x, spot = _spot(v, stands, i), mine = id == _me && can.contains(i);
        final lift = stands == Ludo.home ? 0.0 : _bounce(id, mine), p = resting[spot];
        if (p == null) {
          out.add(resting[spot] = _Piece(i, spot, [(corner, 1)], scale: stands == Ludo.yard ? 1.3 : 1, lift: lift, can: mine));
          continue;
        }
        p.lift = max(p.lift, lift);
        if (mine && !p.can) {
          p
            ..can = true
            ..i = i;
        }
        final k = p.parts.indexWhere((x) => x.$1 == corner);
        k < 0 ? p.parts.add((corner, 1)) : p.parts[k] = (corner, p.parts[k].$2 + 1);
      }
    }
    // A shared token is a little bigger. The square just landed on grows with a spring.
    final spring = w == null || ms < w.land || calm ? 1.0 : Ease.pop.transform(((ms - w.land) / Ludo.restMs).clamp(0.0, 1.0));
    final landed = w == null || _corner(w.id) == null ? null : _spot(_seen(_corner(w.id)!), w.to, w.i);
    for (final p in resting.values.where((p) => p.count > 1)) {
      p.scale = 1 + .22 * (p.at == landed ? spring : 1);
    }
    return [...out.where((p) => !p.top), ...out.where((p) => p.top)];
  }

  void _tap(Offset p, double cell) {
    if (!_mine || _g['step'] != 'move' || !_shown) return;
    final near = [
      for (final x in _pieces())
        if (x.can) (x.i, (x.at - p / cell).distance * cell),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    if (near.isEmpty || near.first.$2 > max(30, cell * 1.4)) return nope('Pick a marked piece');
    _pick(near.first.$1);
  }

  void _pick(int i) {
    Buzz.light();
    widget.room.act({'i': i});
  }

  String _words() {
    final who = nameOf(widget.room, _g['turn'] as String), step = _g['step'];
    if (widget.m.phase != Phase.play) return 'Round over';
    if (!_shown) return _mine ? 'Rolling' : '$who rolls';
    if (step == 'busy' && _g['stuck'] == 'six') return 'Three sixes, turn gone';
    if (step == 'busy') return '$who got $_die${_g['stuck'] == null ? '' : ', no move'}';
    if (!_mine) return step == 'roll' ? '$who rolls' : '$who got $_die';
    if (step == 'move') return '$_die, pick a piece';
    if (_g['again'] == true) return 'Roll again!';
    final out = ((_g['at'] as Map)[_me] as List).any((x) => x != Ludo.yard && x != Ludo.home);
    return out ? 'Tap to roll' : 'Roll a six';
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m, turn = _g['turn'] as String, corners = (_g['corner'] as Map).cast<String, int>();
    final text = _words(), roomy = Dock.fits(context), pad = roomy ? 112.0 : 76.0;
    final canRoll = _mine && _g['step'] == 'roll', color = C.ludo[corners[turn] ?? 0];
    final view = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: lit(C.paper, radius: 26, depth: 6),
              child: LayoutBuilder(
                builder: (_, b) {
                  final cell = b.maxWidth / 15;
                  return GestureDetector(
                    onTapUp: (d) => _tap(d.localPosition, cell),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: ValueListenableBuilder(
                              valueListenable: Art.version,
                              builder: (_, _, _) => CustomPaint(
                                painter: _Field(
                                  [for (var v = 0; v < 4; v++) (v + (_corner(_me) ?? 0)) % 4],
                                  {for (final c in corners.values) c},
                                  m.phase == Phase.play ? corners[turn] : null,
                                  Art.of('l-star'),
                                ),
                              ),
                            ),
                          ),
                        ),
                        for (final MapEntry(key: id, value: c) in corners.entries)
                          Positioned.fromRect(
                            rect: Rect.fromCircle(center: _turned(const Offset(3, 12), _seen(c)) * cell, radius: cell),
                            child: Semantics(
                              label: '${nameOf(widget.room, id)}, ${_names[c]}, ${((_g['at'] as Map)[id] as List).where((x) => x == Ludo.home).length} home',
                              child: Buddy(
                                widget.room.player(id)?.look ?? const [0, 0, 0, 0, 0],
                                size: cell * 2.1,
                                mood: m.winners?.contains(id) ?? false
                                    ? Mood.cheer
                                    : turn == id && m.phase == Phase.play
                                    ? Mood.happy
                                    : Mood.idle,
                              ),
                            ),
                          ),
                        Positioned.fromRect(
                          rect: Rect.fromCircle(center: Offset(7.5, 7.5) * cell, radius: cell * .62),
                          child: DecoratedBox(
                            decoration: const BoxDecoration(color: C.paper, shape: BoxShape.circle),
                            child: Icon(SolarIconsBold.crownMinimalistic, size: cell * .9, color: C.sun),
                          ),
                        ),
                        Positioned.fill(
                          child: RepaintBoundary(child: CustomPaint(painter: _Pieces(this))),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        SizedBox(height: roomy ? 18 : 10),
        Tap(
          sound: null,
          scale: .95,
          label: canRoll ? 'Roll the die' : text,
          onTap: canRoll ? () => widget.room.act({'roll': true}) : null,
          child: Flex(
            direction: roomy ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            children: [
              // In the colour of this phone's player when it is theirs to roll, white otherwise.
              SizedBox.square(
                dimension: pad,
                child: RepaintBoundary(
                  child: TweenAnimationBuilder<Color?>(
                    duration: Ease.base,
                    tween: ColorTween(end: canRoll || (_mine && !_shown) ? color : C.paper),
                    builder: (_, body, _) => CustomPaint(
                      painter: _Die(_throw, _beat, from: _was, to: _die, seed: _g['rolls'] as int, dots: color, body: body!, ask: canRoll),
                    ),
                  ),
                ),
              ),
              SizedBox(width: 12, height: roomy ? 2 : 0),
              // The old words go at once, so two lines never lie on each other.
              Semantics(
                liveRegion: true,
                child: AnimatedSwitcher(
                  duration: Ease.fast,
                  reverseDuration: Duration.zero,
                  child: Text(text, key: ValueKey(text), maxLines: 1, style: T.display(23)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: view),
        if (_party > 0) Positioned.fill(child: Confetti(Party.confetti, key: ValueKey(_party))),
      ],
    );
  }
}

/// The board itself. Painted once, then again only when the turn moves on.
class _Field extends CustomPainter {
  _Field(this.corners, this.taken, this.turn, this.star);

  /// The real corner at each place, from the bottom left.
  final List<int> corners;
  final Set<int> taken;
  final int? turn;
  final ui.Image? star;

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 15);
    final p = Paint();
    void tile(Offset o, Color color) {
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: .9, height: .9), const Radius.circular(.24));
      c
        ..drawRRect(r.shift(const Offset(0, .06)), p..color = Color.lerp(color, C.ink, .16)!)
        ..drawRRect(r, p..color = color);
    }

    for (var v = 0; v < 4; v++) {
      final corner = corners[v], full = C.ludo[corner], on = taken.contains(corner), color = on ? full : C.tint(full, .55);
      for (var i = 0; i < 13; i++) {
        final o = _spot(v, i, 0);
        tile(
          o,
          i == 0
              ? color
              : i == 8
              ? const Color(0xFFFFF0C2)
              : const Color(0xFFF3F2F9),
        );
        if (i == 0) _mark(c, o, v);
        if (i == 8 && star != null) _picture(c, star!, o - const Offset(0, .04), 1.06);
      }
      for (var k = 51; k < Ludo.home; k++) {
        tile(_spot(v, k, 0), color);
      }
      _arrow(c, _spot(v, 50 - 39, 0), v + 1, C.ludo[corners[(v + 1) % 4]]);
      _yard(c, _turned(const Offset(3, 12), v), color, lit: turn == corner);
      final wedge = Path()..addPolygon([_turned(const Offset(6.06, 8.94), v), _turned(const Offset(8.94, 8.94), v), const Offset(7.5, 7.5)], true);
      c
        ..drawPath(wedge, p..color = color)
        ..drawPath(
          wedge,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = .1
            ..color = C.paper,
        );
    }
  }

  /// A ring on a start square: safe, and where pieces come out.
  void _mark(Canvas c, Offset o, int v) => c.drawCircle(
    o,
    .24,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .11
      ..color = const Color(0xE6FFFFFF),
  );

  /// Points into the lane of the corner whose pieces turn off here.
  void _arrow(Canvas c, Offset o, int v, Color color) {
    final a = _turned(const Offset(7.5, 7.3), v) - const Offset(7.5, 7.5), dir = a / a.distance, side = Offset(-dir.dy, dir.dx);
    c.drawPath(
      Path()
        ..moveTo((o - dir * .12 + side * .2).dx, (o - dir * .12 + side * .2).dy)
        ..lineTo((o + dir * .14).dx, (o + dir * .14).dy)
        ..lineTo((o - dir * .12 - side * .2).dx, (o - dir * .12 - side * .2).dy),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = .13
        ..color = color,
    );
  }

  void _yard(Canvas c, Offset o, Color color, {required bool lit}) {
    final box = Rect.fromCenter(center: o, width: 5.8, height: 5.8), r = RRect.fromRectAndRadius(box, const Radius.circular(1.15));
    c
      ..drawRRect(r.shift(const Offset(0, .12)), Paint()..color = C.deep(color, .22))
      ..drawRRect(r, Paint()..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, [C.tint(color, .22), color, C.deep(color, .05)], [0, .55, 1]));
    if (lit) {
      c.drawRRect(
        r.deflate(.24),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .16
          ..color = const Color(0xE6FFFFFF),
      );
    }
    final well = RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: 4.7, height: 4.7), const Radius.circular(.9));
    c
      ..drawRRect(well, Paint()..color = C.deep(color, .16))
      ..drawRRect(well.shift(const Offset(0, .1)).deflate(.05), Paint()..color = C.tint(color, .86));
    for (var i = 0; i < 4; i++) {
      final at = o + _spot(0, Ludo.yard, i) - const Offset(3, 12);
      c
        ..drawCircle(at, .56, Paint()..color = C.tint(color, .45))
        ..drawCircle(at + const Offset(0, .07), .5, Paint()..color = C.tint(color, .64));
    }
  }

  @override
  bool shouldRepaint(_Field o) => o.turn != turn || o.star != star || o.taken.length != taken.length || o.corners.first != corners.first;
}

void _picture(Canvas c, ui.Image img, Offset o, double size) => c.drawImageRect(
  img,
  Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
  Rect.fromCenter(center: o, width: size, height: size),
  Paint()..filterQuality = FilterQuality.medium,
);

/// Everything that moves on the board: the coloured trail, then the tokens.
class _Pieces extends CustomPainter {
  _Pieces(this.s) : super(repaint: Listenable.merge([s._walk, s._throw, s._beat, Art.version]));
  final _LudoViewState s;

  static const _shade = Color(0xFF2A2550);

  /// Numbers for shared squares, laid out once. There are twelve at most.
  static final _labels = <String, TextPainter>{};

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 15);
    _trail(c);
    final all = s._pieces();
    for (final p in all) {
      _token(c, p);
    }
    _sparks(c);
    _safe(c);
  }

  /// Squares just walked over keep the colour for a moment, then let go.
  void _trail(Canvas c) {
    final w = s._go, corner = w == null ? null : s._corner(w.id);
    if (w == null || corner == null || !s._walk.isAnimating) return;
    final v = s._seen(corner), ms = s._ms;
    for (var k = 0; k <= w.hops; k++) {
      final at = w.from == Ludo.yard ? (k == 0 ? Ludo.yard : 0) : w.from + k, age = ms - k * w.hopMs;
      if (at == Ludo.yard || at == Ludo.home || age < 0) continue;
      final on = (age / 120).clamp(0.0, 1.0) * (1 - Ease.inOut.transform(((age - 320) / 780).clamp(0.0, 1.0)));
      // Starts and lanes already have a colour, so those light up instead.
      final color = at % 13 == 0 || at > 50 ? C.paper : C.ludo[corner];
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: _spot(v, at, 0), width: .9, height: .9), const Radius.circular(.24)),
        Paint()..color = color.withValues(alpha: .55 * on),
      );
    }
  }

  /// One piece is a small pawn. A shared square is a flat coin: one slice for each
  /// colour, and a number where a colour has more than one.
  void _token(Canvas c, _Piece p) {
    final one = p.count == 1, img = Art.of('${one ? 'l' : 'k'}-${p.parts.first.$1}');
    if (img == null) return;
    final size = 1.06 * p.scale * (1 + p.lift * .06), o = p.at - Offset(0, .04 + p.lift * .3);
    c.drawOval(
      Rect.fromCenter(center: p.at + Offset(0, .20 * p.scale), width: size * (.94 - min(p.lift, 1) * .2), height: size * (.66 - min(p.lift, 1) * .2)),
      Paint()..color = _shade.withValues(alpha: .30 - min(p.lift, 1) * .14),
    );
    _picture(c, img, o, size);
    if (one) return;
    final face = Rect.fromCenter(center: o - Offset(0, size * .042), width: size * .60, height: size * .465), n = p.parts.length;
    if (n == 1) return _number(c, p.parts.first, face.center, size * .0062);
    // Slices start on the left, so two colours lie side by side.
    final turn = 2 * pi / n, from = n == 2 ? pi / 2 : -pi / 2;
    for (final (k, part) in p.parts.indexed) {
      c.drawArc(face, from + k * turn, turn, true, Paint()..color = C.ludo[part.$1]);
    }
    final line = Paint()
      ..color = C.paper
      ..strokeWidth = size * .035;
    for (var k = 0; k < n; k++) {
      final d = Offset(cos(from + k * turn) * face.width / 2, sin(from + k * turn) * face.height / 2);
      c.drawLine(face.center, face.center + d, line);
    }
    for (final (k, part) in p.parts.indexed) {
      if (part.$2 < 2) continue;
      final a = from + (k + .5) * turn;
      _number(c, part, face.center + Offset(cos(a) * face.width * .26, sin(a) * face.height * .27), size * (n == 2 ? .0042 : .0036));
    }
  }

  void _number(Canvas c, (int, int) part, Offset o, double scale) {
    final (corner, n) = part;
    // Laid out large and scaled down: tiny font sizes lose their shape.
    final t = _labels['$n$corner'] ??= TextPainter(
      text: TextSpan(
        text: '$n',
        style: T.count(100, color: C.ludo[corner] == C.sun ? C.ink : C.paper),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    c
      ..save()
      ..translate(o.dx, o.dy)
      ..scale(scale, scale * .9);
    t.paint(c, Offset(-t.width / 2, -t.height * .47));
    c.restore();
  }

  /// A little sign over a piece that reached a star.
  void _safe(Canvas c) {
    final w = s._go, corner = w == null ? null : s._corner(w.id);
    if (w == null || corner == null || !s._walk.isAnimating || !Ludo.stars.contains(Ludo.square(corner, w.to))) return;
    final f = (s._ms - w.land) / (Ludo.restMs + _LudoViewState._trailMs);
    if (f <= 0 || f >= 1) return;
    final t = _labels['safe'] ??= TextPainter(
      text: TextSpan(
        text: 'Bach gaya!',
        style: T.body(100, weight: 750, color: C.paper, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    const k = .0062;
    final spot = _spot(s._seen(corner), w.to, w.i), half = t.width * k / 2 + .3;
    final grow = Calm.on.value ? 1.0 : Ease.pop.transform((f / .16).clamp(0, 1)), gone = 1 - ((f - .8) / .2).clamp(0.0, 1.0);
    // Stays on the board, even over a star at its edge.
    final o = Offset(spot.dx.clamp(half + .1, 14.9 - half), max(.7, spot.dy - 1.35 - f * .25));
    c
      ..save()
      ..translate(o.dx, o.dy)
      ..scale(grow)
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: half * 2, height: .98), const Radius.circular(.49)),
        Paint()..color = C.ink.withValues(alpha: gone),
      )
      ..scale(k);
    if (gone > .4) t.paint(c, Offset(-t.width / 2, -t.height * .46));
    c.restore();
  }

  /// A small sparkle where a piece lands, and real fireworks when one gets home.
  void _sparks(Canvas c) {
    final w = s._go, corner = w == null ? null : s._corner(w.id);
    if (w == null || corner == null || !s._walk.isAnimating || Calm.on.value) return;
    final age = s._ms - w.land, o = _spot(s._seen(corner), w.to, w.i);
    if (age <= 0) return;
    if (w.to != Ludo.home) return _burst(c, o, age / 480, dots: 10, reach: w.cut.isEmpty ? .95 : 1.7, seed: w.to, corner: corner);
    for (final (k, (dx, dy, wait)) in const [(0.0, 0.0, 0.0), (-2.6, -1.7, 160.0), (2.5, -2.1, 300.0), (.2, -3.3, 430.0)].indexed) {
      _burst(c, o + Offset(dx, dy), (age - wait) / 700, dots: 18, reach: k == 0 ? 2.8 : 2.1, seed: k, corner: corner);
    }
  }

  /// Dots fly out fast, slow down, sink a little and go out.
  void _burst(Canvas c, Offset o, double f, {required int dots, required double reach, required int seed, required int corner}) {
    if (f <= 0 || f >= 1) return;
    final out = Curves.easeOutCubic.transform(f), pen = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < dots; i++) {
      final far = reach * (i.isEven ? 1 : .62), d = Offset.fromDirection(i * 2 * pi / dots + seed), sink = Offset(0, f * f * reach * .22);
      pen
        ..color = [C.ludo[corner], C.sun, C.paper, C.pink][i % 4].withValues(alpha: 1 - f * f)
        ..strokeWidth = .15 * (1 - f) + .04;
      c.drawLine(o + d * far * (out - .16 * (1 - f)).clamp(0.0, 1.0) + sink, o + d * far * out + sink, pen);
    }
  }

  @override
  bool shouldRepaint(_Pieces o) => true;

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (final p in s._pieces())
          if (p.can)
            CustomPainterSemantics(
              rect: Rect.fromCircle(center: p.at * (size.width / 15), radius: size.width / 15),
              properties: SemanticsProperties(label: 'Move piece ${p.i + 1}', button: true, textDirection: TextDirection.ltr, onTap: () => s._pick(p.i)),
            ),
      ];

  @override
  bool shouldRebuildSemantics(_Pieces o) => true;
}

/// A small white cube: tumbles in space, three bounces, and lies flat on [to].
/// Its dots take the colour of whoever plays.
class _Die extends CustomPainter {
  _Die(this.t, this.beat, {required this.from, required this.to, required this.seed, required this.dots, required this.body, required this.ask})
    : super(repaint: Listenable.merge([t, beat]));
  final Animation<double> t, beat;
  final int from, to, seed;

  /// White dots on a coloured die, coloured dots on a white one.
  final Color dots, body;
  final bool ask;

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
    final calm = Calm.on.value, ms = t.value * _LudoViewState._throwMs, moving = ms < _LudoViewState._landMs;
    // With less motion it still rolls, but only once around and low.
    final up = _height(ms) * (calm ? .4 : 1), e = moving ? const Cubic(.3, .5, .4, 1).transform(ms / _LudoViewState._landMs) : 1.0;
    final wait = ask && t.value == 1 ? sin(beat.value * 2 * pi) : 0.0;
    final k = s.width * .29, rest = s.center(Offset.zero), o = rest - Offset(0, up * s.height * .55 + wait.abs() * 2);
    c.drawOval(
      Rect.fromCenter(center: rest + Offset(0, k * 1.3), width: k * 2 * (1 - up * .4), height: k * .4 * (1 - up * .4)),
      Paint()
        ..color = const Color(0xFF2A2550).withValues(alpha: .16 - up * .08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    // From the old number to the new one, plus whole turns about a slanted axis.
    // Both ends are exact, so nothing jumps.
    final r = Random(seed), axis = Matrix4.rotationZ(r.nextDouble() * 2 * pi);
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
      final dot = n == 1 ? .25 : .165;
      for (final (x, y) in _pips[n]!) {
        c.drawCircle(Offset(x * .46, y * .46), dot, ink);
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
  bool shouldRepaint(_Die o) => o.to != to || o.from != from || o.seed != seed || o.dots != dots || o.body != body || o.ask != ask;
}
