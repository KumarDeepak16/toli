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
    final others = [
      for (final id in m.all)
        if (id != me && (hands.containsKey(id) || alive.contains(id))) id,
    ];
    final String title;
    if (show) {
      title = best < 0 ? 'Again!' : '${_names[best][0].toUpperCase()}${_names[best].substring(1)} wins';
    } else {
      title = !inIt
          ? (m.all.contains(me) ? 'You are out' : 'Watching')
          : mine == null
          ? 'Pick your hand'
          : 'Locked in';
    }
    return Column(
      children: [
        // The result is held back until the hands have landed.
        TweenAnimationBuilder<double>(
          key: ValueKey('${g['throw']}$show'),
          tween: Tween(begin: 0, end: 1),
          duration: show && !Calm.on.value ? _throwTime * _HandState.lands : Duration.zero,
          builder: (_, v, _) => Status(v < 1 ? 'Stone, paper, scissors' : title, sub: !show && alive.length > 2 ? '${alive.length} still standing' : null),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: LayoutBuilder(
            builder: (_, b) {
              final two = others.length == 1 && inIt;
              final n = others.length;
              final cols = two || n <= 1
                  ? 1
                  : n <= 4
                  ? 2
                  : 4;
              final rows = (n / cols).ceil().clamp(1, 3);
              final area = two ? b.maxHeight / 2 : b.maxHeight * (inIt ? .68 : 1);
              final size = min(min(area / rows - 26, b.maxWidth / cols - 14), 210.0).clamp(40.0, 210.0);
              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: b.maxWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final id in others)
                              _Hand(
                                key: ValueKey('$id${g['throw']}'),
                                hand: show ? hands[id] : null,
                                ready: locked.contains(id),
                                size: size,
                                look: room.player(id)?.look,
                                won: best >= 0 && hands[id] == best,
                                lost: best >= 0 && hands[id] != best,
                                from: -1,
                                label: nameOf(room, id),
                                over: two,
                              ),
                          ],
                        ),
                        if (inIt)
                          _Hand(
                            key: ValueKey('me${g['throw']}'),
                            hand: mine,
                            ready: mine != null,
                            size: two ? size : min(size, b.maxHeight * .3),
                            look: room.me.look,
                            won: best >= 0 && mine == best,
                            lost: best >= 0 && mine != best,
                            from: 1,
                            label: 'You',
                            clash: show,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSlide(
          offset: Offset(0, !show && inIt && mine == null ? 0 : .2),
          duration: Ease.base,
          curve: Ease.out,
          child: AnimatedOpacity(
            opacity: !show && inIt && mine == null ? 1 : .35,
            duration: Ease.base,
            child: Row(
              children: [
                for (var h = 0; h < 3; h++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Tap(
                        sound: 'place',
                        label: _names[h],
                        onTap: !show && inIt && mine == null && m.phase == Phase.play ? () => room.act({'h': h}) : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: lit(const [Color(0xFFBFD6FF), Color(0xFFFFDC85), Color(0xFFFFB8D2)][h], radius: 26, depth: 5),
                          child: Column(
                            children: [
                              GameArt(_names[h], size: 74),
                              const SizedBox(height: 4),
                              Text('${_names[h][0].toUpperCase()}${_names[h].substring(1)}', style: T.body(15, weight: 620)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

const _throwTime = Duration(milliseconds: 1050);

/// One hand. It bobs as a fist until everyone is in, then all fists shake
/// twice, open, and land together.
class _Hand extends StatefulWidget {
  const _Hand({
    super.key,
    required this.hand,
    required this.ready,
    required this.size,
    required this.look,
    required this.won,
    required this.lost,
    required this.from,
    required this.label,
    this.clash = false,
    this.over = false,
  });
  final int? hand;
  final bool ready, won, lost, clash;

  /// Reaches in from the top, facing you.
  final bool over;
  final double size;
  final List<int>? look;

  /// 1 strikes upwards, -1 downwards.
  final int from;
  final String label;
  @override
  State<_Hand> createState() => _HandState();
}

class _HandState extends State<_Hand> with TickerProviderStateMixin {
  /// The part of the throw at which the fist opens.
  static const lands = .62;
  late final _c = AnimationController(vsync: this, duration: _throwTime);
  late final _idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  bool get _shown => widget.hand != null && (widget.from < 0 || widget.clash);

  @override
  void initState() {
    super.initState();
    if (_shown) _c.value = 1;
    _bob();
  }

  @override
  void didUpdateWidget(_Hand old) {
    super.didUpdateWidget(old);
    final was = old.hand != null && (old.from < 0 || old.clash);
    if (_shown && !was) Calm.on.value ? _c.value = 1 : _c.forward(from: 0);
    _bob();
  }

  /// Bobbing means still choosing.
  void _bob() {
    final go = !widget.ready && !_shown && !Calm.on.value;
    if (go && !_idle.isAnimating) _idle.repeat(reverse: true);
    if (!go && _idle.isAnimating) _idle.animateTo(0, duration: Ease.fast);
  }

  @override
  void dispose() {
    _c.dispose();
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget, size = w.size;
    return Semantics(
      label: '${w.label}: ${w.hand == null ? (w.ready ? 'ready' : 'choosing') : _names[w.hand!]}',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: Listenable.merge([_c, _idle]),
        builder: (_, _) {
          final t = _c.value, throwing = _c.isAnimating && t < lands;
          final after = _shown && !throwing ? ((t - lands) / (1 - lands)).clamp(0.0, 1.0) : 0.0;
          final open = throwing ? 0 : (w.hand ?? 0);
          double lift = 0, turn = 0, scale = 1;
          if (throwing) {
            final p = sin(t / lands * 2 * pi - pi / 2) * .5 + .5;
            lift = -p * size * .16;
            turn = -p * .16;
          } else if (_shown) {
            // Land past the mark, then settle; winners grow, losers shrink.
            final hit = sin(after * pi) * (1 - after);
            lift = hit * size * .22;
            scale = 1 + hit * .22 + (w.won ? .10 : (w.lost ? -.18 : 0)) * Curves.easeOut.transform(after);
            if (w.lost) turn = .12 * after;
          } else {
            lift = -Curves.easeInOut.transform(_idle.value) * size * .07;
            turn = -_idle.value * .07;
          }
          return Opacity(
            opacity: w.lost ? 1 - .5 * after : 1,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: size,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      if (_c.isAnimating && after > 0) Positioned.fill(child: CustomPaint(painter: _Burst(after))),
                      Transform.translate(
                        offset: Offset(0, lift * w.from),
                        child: Transform.rotate(
                          angle: (w.over ? pi : 0) + turn,
                          child: Transform.scale(
                            scale: scale,
                            child: GameArt(_names[open], size: size),
                          ),
                        ),
                      ),
                      if (w.ready && !_shown && w.from < 0)
                        Positioned(
                          right: size * .06,
                          bottom: size * .06,
                          child: Rise(
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(color: C.ink, shape: BoxShape.circle),
                              child: Icon(SolarIconsBold.checkCircle, size: (size * .16).clamp(14, 26), color: C.sun),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  width: max(size, 62),
                  height: 26,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Buddy(w.look ?? const [0, 0, 0, 0, 0], size: 24, alive: false),
                      if (size >= 90) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(w.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(14, weight: 620)),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Short strokes flying out where a hand lands.
class _Burst extends CustomPainter {
  _Burst(this.t);
  final double t;

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), r = s.width / 2, p = Curves.easeOutCubic.transform(t);
    final ink = Paint()
      ..color = C.ink.withValues(alpha: (1 - t).clamp(0, 1))
      ..strokeWidth = r * .06
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 10; i++) {
      final d = Offset.fromDirection(i * pi / 5 + .3);
      c.drawLine(o + d * r * (.75 + .30 * p), o + d * r * (.85 + .50 * p), ink);
    }
  }

  @override
  bool shouldRepaint(_Burst old) => old.t != t;
}
