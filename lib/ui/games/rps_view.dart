import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/game.dart';
import '../../net/room.dart';
import '../art.dart';
import '../buddy.dart';
import '../game_screen.dart';
import '../kit.dart';
import '../theme.dart';

const _names = ['stone', 'paper', 'scissors'];

/// Which hand wins this throw, or -1 when nothing is decided.
int bestHand(Iterable<int> hands) {
  final kinds = hands.toSet();
  if (kinds.length != 2) return -1;
  final [a, b] = [...kinds];
  return (a - b) % 3 == 1 ? a : b;
}

class RpsView extends StatelessWidget {
  const RpsView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;

  @override
  Widget build(BuildContext context) {
    final g = m.g!, me = room.me.id;
    final show = g['show'] == true, alive = (g['alive'] as List).cast<String>(), locked = (g['locked'] as List).cast<String>();
    final hands = (g['hands'] as Map).cast<String, int>();
    final mine = hands[me], best = show ? bestHand(hands.values) : -1;
    final inIt = m.all.contains(me) && (alive.contains(me) || show && mine != null);
    final canPick = !show && inIt && mine == null && m.phase == Phase.play;
    _Arm arm(String id) => _Arm(
      hand: show ? hands[id] : null,
      ready: locked.contains(id) || hands.containsKey(id),
      won: best >= 0 && hands[id] == best,
      lost: best >= 0 && hands[id] != best,
      look: room.player(id)?.look ?? const [0, 0, 0, 0, 0],
      label: nameOf(room, id),
    );
    final others = [
      for (final id in m.all)
        if (id != me && (hands.containsKey(id) || alive.contains(id))) arm(id),
    ];
    // You reach in from the left. Someone watching sees the table split in two.
    final half = (others.length / 2).ceil();
    return Column(
      children: [
        Expanded(
          child: _Arena(
            key: ValueKey(g['throw']),
            show: show,
            left: inIt ? [arm(me)] : others.take(half).toList(),
            right: inIt ? others : others.skip(half).toList(),
            title: show
                ? (best < 0 ? 'Again!' : '${_title(best)} wins')
                : !inIt
                ? (m.all.contains(me) ? 'You are out' : 'Watching')
                : mine == null
                ? 'Pick your hand'
                : 'Locked in',
            sub: !show && alive.length > 2 ? '${alive.length} still standing' : null,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var h = 0; h < 3; h++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: _Choice(h, picked: mine == h, dim: !canPick && mine != h, onTap: canPick ? () => room.act({'h': h}) : null),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

String _title(int h) => '${_names[h][0].toUpperCase()}${_names[h].substring(1)}';

/// A card with the hand coming up out of its lower edge.
class _Choice extends StatelessWidget {
  const _Choice(this.h, {required this.picked, required this.dim, required this.onTap});
  final int h;
  final bool picked, dim;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tap(
    sound: 'place',
    label: _names[h],
    onTap: onTap,
    child: AnimatedOpacity(
      opacity: dim ? .42 : 1,
      duration: Ease.base,
      child: Container(
        height: 132,
        decoration: lit(const [Color(0xFFBFD6FF), Color(0xFFFFDC85), Color(0xFFFFB8D2)][h], radius: 28, depth: picked ? 0 : 5, ring: picked ? C.ink : null),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(top: 10, child: Text(_title(h), style: T.body(16, weight: 680))),
              Positioned(bottom: -3, child: GameArt(_names[h], size: 102)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Arm {
  const _Arm({required this.hand, required this.ready, required this.won, required this.lost, required this.look, required this.label});

  /// Null until everyone shows.
  final int? hand;
  final bool ready, won, lost;
  final List<int> look;
  final String label;
}

/// Arms reach in from both edges of the screen. Fists sway while people choose,
/// pump three times, open together and meet in the middle.
class _Arena extends StatefulWidget {
  const _Arena({super.key, required this.show, required this.left, required this.right, required this.title, required this.sub});
  final bool show;
  final List<_Arm> left, right;
  final String title;
  final String? sub;
  @override
  State<_Arena> createState() => _ArenaState();
}

class _ArenaState extends State<_Arena> with TickerProviderStateMixin {
  /// The part of the throw at which fists open.
  static const _lands = .68;
  // The throw is the game, not decoration: it plays in battery saver too, at its own speed.
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1550), animationBehavior: AnimationBehavior.preserve);
  late final _idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));

  @override
  void initState() {
    super.initState();
    if (widget.show) _c.value = 1;
    _sway();
  }

  @override
  void didUpdateWidget(_Arena old) {
    super.didUpdateWidget(old);
    if (widget.show && !old.show) _c.forward(from: 0);
    _sway();
  }

  void _sway() {
    final go = !widget.show && !Calm.on.value && [...widget.left, ...widget.right].any((a) => !a.ready);
    if (go && !_idle.isAnimating) _idle.repeat(reverse: true);
    if (!go && _idle.isAnimating) _idle.animateTo(0, duration: Ease.fast);
  }

  @override
  void dispose() {
    _c.dispose();
    _idle.dispose();
    super.dispose();
  }

  bool get _pumping => _c.isAnimating && _c.value < _lands;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      AnimatedBuilder(
        animation: _c,
        // Counted out loud; the result waits until the hands have landed.
        builder: (_, _) => Status(_pumping ? _title((_c.value / _lands * 3).floor().clamp(0, 2)) : widget.title, sub: widget.sub),
      ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, b) {
            final w = MediaQuery.sizeOf(context).width, h = b.maxHeight;
            // Past the page margins, out to the real edges of the screen.
            return OverflowBox(
              minWidth: w,
              maxWidth: w,
              child: AnimatedBuilder(
                animation: Listenable.merge([_c, _idle]),
                builder: (_, _) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Positioned.fill(
                      child: RepaintBoundary(child: CustomPaint(painter: _Bolt())),
                    ),
                    if (_c.isAnimating && !_pumping) Positioned.fill(child: CustomPaint(painter: _Burst((_c.value - _lands) / (1 - _lands)))),
                    for (final (i, a) in widget.right.indexed) ..._arm(a, i, widget.right.length, w, h, mirror: true),
                    for (final (i, a) in widget.left.indexed) ..._arm(a, i, widget.left.length, w, h, mirror: false),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ],
  );

  /// [u] is half the breadth of an arm picture, which is 3.2 u long.
  List<Widget> _arm(_Arm a, int i, int n, double w, double h, {required bool mirror}) {
    final row = h / n, u = min(min(w * .235, row / 1.35), 130.0), long = 3.2 * u;
    // The tip rests short of the middle, but the sleeve always runs off the screen.
    final tip = min(w * .485, long - .8 * u), y = row * (i + .5);
    final t = _c.value, after = widget.show && !_pumping ? ((t - _lands) / (1 - _lands)).clamp(0.0, 1.0) : 0.0;
    double dx = 0, turn = 0, fade = 1;
    if (_pumping) {
      final beat = t / _lands * 3, up = sin(beat % 1 * pi);
      turn = -up * .25;
      // In, out, in: the zigzag.
      dx = (beat.floor().isEven ? 1 : -1) * up * u * .22;
    } else if (widget.show) {
      final hit = sin(after * pi) * (1 - after), e = Curves.easeOutCubic.transform(after);
      dx = hit * u * .34;
      if (a.won) dx += e * u * .30;
      if (a.lost) {
        dx -= e * u * .42;
        turn = e * .09;
        fade = 1 - e * .45;
      }
    } else if (!a.ready) {
      final v = Curves.easeInOut.transform(i.isEven == mirror ? 1 - _idle.value : _idle.value);
      turn = (v - .5) * .11;
      dx = (v - .5) * u * .10;
    }
    final art = 'a-${_names[_pumping ? 0 : (a.hand ?? 0)]}';
    Widget arm = Transform(
      alignment: Alignment.centerLeft,
      transform: Matrix4.translationValues(dx, 0, 0)..rotateZ(turn),
      child: RotatedBox(
        quarterTurns: 1,
        child: ListenableBuilder(
          listenable: Art.version,
          builder: (_, _) => RawImage(
            image: Art.of(art),
            width: 2 * u,
            height: long,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
            opacity: AlwaysStoppedAnimation(fade),
          ),
        ),
      ),
    );
    if (mirror) arm = Transform.flip(flipX: true, child: arm);
    final many = n > 1, edge = 10.0;
    return [
      Positioned(
        left: mirror ? null : tip - long,
        right: mirror ? tip - long : null,
        top: y - u,
        width: long,
        height: 2 * u,
        child: Semantics(label: '${a.label}: ${a.hand == null ? (a.ready ? 'ready' : 'choosing') : _names[a.hand!]}', child: arm),
      ),
      if (many || a.ready && !widget.show)
        Positioned(
          left: mirror ? null : edge,
          right: mirror ? edge : null,
          top: y - 17,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (many) Buddy(a.look, size: 34, alive: false) else const SizedBox.square(dimension: 34),
              if (a.ready && !widget.show)
                Positioned(
                  right: many ? -7 : 4,
                  bottom: many ? -5 : 4,
                  child: Container(
                    decoration: const BoxDecoration(color: C.ink, shape: BoxShape.circle),
                    child: Icon(SolarIconsBold.checkCircle, size: many ? 18 : 26, color: C.sun),
                  ),
                ),
            ],
          ),
        ),
    ];
  }
}

/// A soft spotlight and the zigzag that parts the two sides.
class _Bolt extends CustomPainter {
  const _Bolt();
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), r = min(s.width * .43, s.height * .47);
    c.drawCircle(o, r, Paint()..color = const Color(0x52FFFFFF));
    const n = 8;
    final p = Path()..moveTo(o.dx + 9, o.dy - r * .92);
    for (var i = 1; i <= n; i++) {
      p.lineTo(o.dx + (i.isEven ? 9 : -9), o.dy - r * .92 + r * 1.84 * i / n);
    }
    c.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xB3FFFFFF),
    );
  }

  @override
  bool shouldRepaint(_Bolt old) => false;
}

/// Short strokes flying out where the hands meet.
class _Burst extends CustomPainter {
  _Burst(this.t);
  final double t;

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), r = min(s.width, s.height) * .40, p = Curves.easeOutCubic.transform(t.clamp(0, 1));
    final ink = Paint()
      ..color = C.paper.withValues(alpha: (1 - t).clamp(0, 1))
      ..strokeWidth = r * .07
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final d = Offset.fromDirection(i * pi / 6 + .26);
      c.drawLine(o + d * r * (.55 + .40 * p), o + d * r * (.70 + .62 * p), ink);
    }
  }

  @override
  bool shouldRepaint(_Burst old) => old.t != t;
}
