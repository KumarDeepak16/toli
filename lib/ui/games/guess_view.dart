import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/game.dart';
import '../../net/room.dart';
import '../buddy.dart';
import '../game_screen.dart';
import '../kit.dart';
import '../theme.dart';

class GuessView extends StatefulWidget {
  const GuessView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;
  @override
  State<GuessView> createState() => _GuessViewState();
}

class _GuessViewState extends State<GuessView> with SingleTickerProviderStateMixin {
  /// Carries a swipe on after the finger lifts, and stops on a whole number.
  late final _roll = AnimationController.unbounded(vsync: this)..addListener(_rolled);
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _typing = false;

  late double _v = _middle;
  double get _middle => ((_low + _high) ~/ 2).toDouble();
  int get _low => (widget.m.g!['low'] as int) + 1;
  int get _high => (widget.m.g!['high'] as int) - 1;
  int get _n => _v.round().clamp(_low, _high);

  @override
  void didUpdateWidget(GuessView old) {
    super.didUpdateWidget(old);
    // From hiding to guessing: start again from the middle.
    if (old.m.g?['step'] != widget.m.g!['step']) {
      _roll.stop();
      _focus.unfocus();
      _v = _middle;
    }
    _v = _v.clamp(_low.toDouble(), _high.toDouble());
  }

  void _set(double v) {
    final before = _n;
    setState(() => _v = v.clamp(_low.toDouble(), _high.toDouble()));
    if (_n != before) Buzz.light();
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _typing) setState(() => _typing = false);
    });
  }

  @override
  void dispose() {
    _roll.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _rolled() {
    if (_roll.value < _low || _roll.value > _high) _roll.stop();
    _set(_roll.value);
  }

  void _drag(double by) {
    _roll.stop();
    _set(_v + by / _Ruler.gap);
  }

  /// [speed] in numbers a second.
  void _fling(double speed) {
    final sim = FrictionSimulation(.04, _v, speed / _Ruler.gap);
    final end = sim.finalX.clamp(_low.toDouble(), _high.toDouble()).roundToDouble();
    final ms = Calm.on.value ? 1 : (180 + (end - _v).abs() * 22).clamp(180, 900).round();
    _roll
      ..value = _v
      ..animateTo(
        end,
        duration: Duration(milliseconds: ms),
        curve: Curves.easeOutCubic,
      );
  }

  /// Turns the big number itself into the box you type in.
  void _type() {
    _roll.stop();
    _text.value = TextEditingValue(
      text: '$_n',
      selection: TextSelection(baseOffset: 0, extentOffset: '$_n'.length),
    );
    setState(() => _typing = true);
    _focus.requestFocus();
  }

  void _step(int by) {
    _roll.stop();
    _set(_n + by.toDouble());
    if (_typing) _text.text = '$_n';
  }

  void _send() {
    _roll.stop();
    _focus.unfocus();
    widget.room.act({'n': _n});
  }

  bool get _fits {
    final n = int.tryParse(_text.text);
    return n != null && n >= _low && n <= _high;
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m, room = widget.room, g = m.g!;
    final tries = (g['tries'] as List).cast<List>(), secret = g['secret'] as int?, me = room.me.id;
    final hiding = g['step'] == 'hide', own = g['mine'] as int?, playing = m.seats.contains(me);
    final mine = hiding ? playing && own == null && m.phase == Phase.play : isMyTurn(m, room);
    final open = secret == null && playing && !(hiding && own != null);
    final shown = secret ?? (hiding && own != null ? own : _n);
    String whose(String id) => id == me ? 'your' : "${nameOf(room, id)}'s";
    final waiting = [
      for (final s in m.seats)
        if (!(g['set'] as List).contains(s)) s,
    ];
    return Column(
      children: [
        Status(
          secret != null
              ? 'Cracked!'
              : hiding
              ? (mine ? 'Hide your number' : (own != null ? 'Hidden' : 'They are hiding numbers'))
              : mine
              ? "Guess ${whose(g['at'] as String)} number"
              : "${nameOf(room, g['turn'] as String)} guesses ${whose(g['at'] as String)} number",
          sub: secret != null
              ? "It was ${whose(tries.last[3] as String)} number"
              : hiding
              ? (mine ? 'Somebody will try to crack it' : 'Waiting for ${waiting.length == 1 ? nameOf(room, waiting.first) : '${waiting.length} players'}')
              : 'Somewhere from $_low to $_high',
        ),
        if (!hiding && own != null && secret == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
              decoration: BoxDecoration(color: const Color(0x80FFFFFF), borderRadius: BorderRadius.circular(18)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(SolarIconsBold.lockKeyhole, size: 16),
                  const SizedBox(width: 6),
                  Text('Your number is $own', style: T.body(15, weight: 640, height: 1.15)),
                ],
              ),
            ),
          ),
        Expanded(
          // Stays the same box when the rows below make way for the keyboard.
          key: const ValueKey('number'),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: open && !_typing ? _type : null,
            onPanUpdate: open && !_typing ? (d) => _drag(-(d.delta.dx + d.delta.dy) * 1.2) : null,
            onPanEnd: open && !_typing ? (d) => _fling(-(d.velocity.pixelsPerSecond.dx + d.velocity.pixelsPerSecond.dy)) : null,
            child: LayoutBuilder(
              builder: (_, b) {
                final size = (b.maxHeight * .74).clamp(56.0, 210.0);
                if (_typing && open) {
                  return Center(
                    child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter('${g['max']}'.length)],
                      onChanged: (_) => setState(() => _fits ? _v = double.parse(_text.text) : null),
                      onSubmitted: (_) => _fits ? null : nope('Pick from $_low to $_high'),
                      style: T.count(size, color: _fits ? C.ink : C.coral),
                      cursorColor: C.coral,
                      decoration: const InputDecoration(border: InputBorder.none, isCollapsed: true),
                    ),
                  );
                }
                return Center(
                  child: FittedBox(
                    child: AnimatedScale(
                      scale: secret != null ? 1.12 : 1,
                      duration: Ease.slow,
                      curve: Ease.pop,
                      child: Semantics(
                        button: open,
                        label: open ? '$shown, tap to type, swipe to change' : '$shown',
                        excludeSemantics: true,
                        child: Text('$shown', style: T.count(size, color: C.ink)),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (open && !_typing)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Tap to type, or swipe', style: T.body(14, color: C.dim)),
          ),
        if (!_typing)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: !open ? null : (d) => _drag(-d.delta.dx),
            onHorizontalDragEnd: !open ? null : (d) => _fling(-(d.primaryVelocity ?? 0)),
            child: Semantics(
              slider: true,
              value: '$_n',
              increasedValue: '${(_n + 1).clamp(_low, _high)}',
              decreasedValue: '${(_n - 1).clamp(_low, _high)}',
              onIncrease: () => _set(_v + 1),
              onDecrease: () => _set(_v - 1),
              child: Container(
                height: 92,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: const Color(0xB8FFFFFF),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: const Color(0xE6FFFFFF)),
                ),
                child: CustomPaint(size: Size.infinite, painter: _Ruler(open ? _v : shown.toDouble(), _low, _high, g['max'] as int)),
              ),
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            Dot(SolarIconsBold.minusCircle, 'One lower', size: 54, bg: C.paper, onTap: !open ? null : () => _step(-1)),
            const SizedBox(width: 10),
            Expanded(child: Pill(mine ? (hiding ? 'Hide $_n' : 'Guess $_n') : 'Wait', onTap: mine && (!_typing || _fits) ? _send : null)),
            const SizedBox(width: 10),
            Dot(SolarIconsBold.addCircle, 'One higher', size: 54, bg: C.paper, onTap: !open ? null : () => _step(1)),
          ],
        ),
        if (!_typing) const SizedBox(height: 12),
        if (!_typing)
          SizedBox(
            height: 54,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              reverse: true,
              itemCount: tries.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, r) {
                final t = tries[tries.length - 1 - r], dir = t[2] as int;
                return Rise(
                  key: ValueKey(tries.length - 1 - r),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
                    decoration: BoxDecoration(color: const Color(0x59FFFFFF), borderRadius: BorderRadius.circular(27)),
                    child: Row(
                      children: [
                        Buddy(room.player(t[0] as String)?.look ?? const [0, 0, 0, 0, 0], size: 40, alive: false),
                        const SizedBox(width: 8),
                        Text('${t[1]}', style: T.count(21)),
                        // At a bigger table it matters whose number was meant.
                        if (m.all.length > 2 && t.length > 3) ...[
                          const SizedBox(width: 6),
                          Buddy(room.player(t[3] as String)?.look ?? const [0, 0, 0, 0, 0], size: 24, alive: false),
                        ],
                        const SizedBox(width: 6),
                        Icon(
                          dir == 0
                              ? SolarIconsBold.checkCircle
                              : dir > 0
                              ? SolarIconsBold.arrowUp
                              : SolarIconsBold.arrowDown,
                          size: 18,
                          semanticLabel: dir == 0
                              ? 'correct'
                              : dir > 0
                              ? 'go higher'
                              : 'go lower',
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Drag to turn. Numbers already ruled out are faded.
class _Ruler extends CustomPainter {
  _Ruler(this.v, this.low, this.high, this.max);
  final double v;
  final int low, high, max;
  static const gap = 15.0;

  @override
  void paint(Canvas c, Size s) {
    final mid = s.width / 2, span = (mid / gap).ceil() + 1;
    for (var n = v.round() - span; n <= v.round() + span; n++) {
      if (n < 1 || n > max) continue;
      final x = mid + (n - v) * gap, on = n >= low && n <= high, big = n % 5 == 0;
      c.drawLine(
        Offset(x, 16),
        Offset(x, big ? 44 : 34),
        Paint()
          ..color = on ? C.ink : const Color(0x30000000)
          ..strokeWidth = big ? 3.4 : 2.4
          ..strokeCap = StrokeCap.round,
      );
      if (n % 10 == 0 || n == 1) {
        final t = TextPainter(
          text: TextSpan(
            text: '$n',
            style: T.body(16, weight: 700, color: on ? C.ink : const Color(0x66000000)),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        t.paint(c, Offset(x - t.width / 2, 56));
        t.dispose();
      }
    }
    c.drawPath(
      Path()
        ..moveTo(mid - 11, 0)
        ..lineTo(mid + 11, 0)
        ..lineTo(mid + 2.5, 50)
        ..quadraticBezierTo(mid, 54, mid - 2.5, 50)
        ..close(),
      Paint()..color = C.coral,
    );
  }

  @override
  bool shouldRepaint(_Ruler o) => o.v != v || o.low != low || o.high != high;
}
