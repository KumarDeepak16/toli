import 'dart:math';

import 'package:material_ui/material_ui.dart';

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
        Status(
          title,
          sub: show
              ? null
              : alive.length > 2
              ? '${alive.length} still standing'
              : null,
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
                          decoration: BoxDecoration(
                            color: const Color(0xA6FFFFFF),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: const Color(0xE6FFFFFF)),
                          ),
                          child: Column(
                            children: [
                              Prop('h-${_names[h]}', size: 78),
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

/// One hand. Hidden hands show the player; on reveal they shake, then slam in.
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
  final int from;
  final String label;
  @override
  State<_Hand> createState() => _HandState();
}

class _HandState extends State<_Hand> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));

  bool get _shown => widget.hand != null && (widget.from < 0 || widget.clash);

  @override
  void initState() {
    super.initState();
    if (_shown) _c.value = 1;
  }

  @override
  void didUpdateWidget(_Hand old) {
    super.didUpdateWidget(old);
    final was = old.hand != null && (old.from < 0 || old.clash);
    if (_shown && !was) Calm.on.value ? _c.value = 1 : _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${widget.label}: ${widget.hand == null ? (widget.ready ? 'ready' : 'choosing') : _names[widget.hand!]}',
    excludeSemantics: true,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = _c.value;
        // Pull back, then strike towards the other hand.
        final dy = _c.isAnimating ? (t < .45 ? sin(t / .45 * pi) * -26 : sin((t - .45) / .55 * pi) * 34) * -widget.from : 0.0;
        return Transform.translate(offset: Offset(0, dy), child: child);
      },
      child: AnimatedScale(
        scale: widget.won
            ? 1.1
            : widget.lost
            ? .8
            : 1,
        duration: const Duration(milliseconds: 360),
        curve: Interval(.3, 1, curve: Ease.pop),
        child: AnimatedOpacity(
          opacity: widget.lost ? .45 : 1,
          duration: const Duration(milliseconds: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: widget.size,
                child: Stack(
                  children: [
                    AnimatedSwitcher(
                      duration: Ease.fast,
                      child: widget.hand != null
                          ? Transform.rotate(
                              key: ValueKey(widget.hand),
                              angle: widget.over ? pi : 0,
                              child: Prop('h-${_names[widget.hand!]}', size: widget.size),
                            )
                          : Container(
                              key: const ValueKey('hidden'),
                              decoration: const BoxDecoration(color: Color(0x66FFFFFF), shape: BoxShape.circle),
                              child: Center(
                                child: Buddy(
                                  widget.look ?? const [0, 0, 0, 0, 0],
                                  size: widget.size * .84,
                                  mood: widget.ready ? Mood.wink : Mood.think,
                                  disc: false,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: max(widget.size, 62),
                child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.body(14, weight: 620)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
