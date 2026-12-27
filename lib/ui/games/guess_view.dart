import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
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

class _GuessViewState extends State<GuessView> {
  late double _v = (_low + _high) / 2;
  int get _low => (widget.m.g!['low'] as int) + 1;
  int get _high => (widget.m.g!['high'] as int) - 1;
  int get _n => _v.round().clamp(_low, _high);

  @override
  void didUpdateWidget(GuessView old) {
    super.didUpdateWidget(old);
    _v = _v.clamp(_low.toDouble(), _high.toDouble());
  }

  void _set(double v) {
    final before = _n;
    setState(() => _v = v.clamp(_low.toDouble(), _high.toDouble()));
    if (_n != before) Buzz.light();
  }

  Future<void> _type() async {
    final n = await sheet<int>(context, (_) => _Type(_low, _high));
    if (n != null && mounted) _set(n.toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m, room = widget.room, g = m.g!;
    final tries = (g['tries'] as List).cast<List>(), mine = isMyTurn(m, room), secret = g['secret'] as int?;
    final shown = secret ?? _n;
    return Column(
      children: [
        Status(
          secret != null
              ? 'Found it'
              : mine
              ? 'Your guess'
              : '${nameOf(room, g['turn'] as String)} is guessing',
          sub: secret != null ? null : 'Somewhere from $_low to $_high',
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (_, b) => Center(
              child: FittedBox(
                child: AnimatedScale(
                  scale: secret != null ? 1.12 : 1,
                  duration: Ease.slow,
                  curve: Ease.pop,
                  child: Tap(
                    onTap: secret != null ? null : _type,
                    label: secret != null ? '$shown' : '$shown, tap to type a number',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Same width as the pen, so the number stays centred.
                        if (secret == null) const SizedBox(width: 40),
                        Text('$shown', style: T.count((b.maxHeight * .74).clamp(64, 210), color: C.ink)),
                        if (secret == null)
                          Container(width: 40, height: 40, decoration: lit(C.paper, depth: 3), child: const Icon(SolarIconsBold.pen, size: 19)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: secret != null ? null : (d) => _set(_v - d.delta.dx / _Ruler.gap),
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
              child: CustomPaint(size: Size.infinite, painter: _Ruler(secret?.toDouble() ?? _v, _low, _high, g['max'] as int)),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Dot(SolarIconsBold.minusCircle, 'One lower', size: 54, bg: C.paper, onTap: secret != null ? null : () => _set(_n - 1.0)),
            const SizedBox(width: 10),
            Expanded(child: Pill(mine ? 'Guess $_n' : 'Wait', onTap: mine ? () => room.act({'n': _n}) : null)),
            const SizedBox(width: 10),
            Dot(SolarIconsBold.addCircle, 'One higher', size: 54, bg: C.paper, onTap: secret != null ? null : () => _set(_n + 1.0)),
          ],
        ),
        const SizedBox(height: 12),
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

/// Type a number instead of dragging to it.
class _Type extends StatefulWidget {
  const _Type(this.low, this.high);
  final int low, high;
  @override
  State<_Type> createState() => _TypeState();
}

class _TypeState extends State<_Type> {
  final _c = TextEditingController();
  int? get _n {
    final n = int.tryParse(_c.text);
    return n != null && n >= widget.low && n <= widget.high ? n : null;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _done() => _n == null ? nope('Pick from ${widget.low} to ${widget.high}') : Navigator.pop(context, _n);

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text('From ${widget.low} to ${widget.high}', style: T.body(16, color: C.dim)),
      TextField(
        controller: _c,
        autofocus: true,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter('${widget.high}'.length)],
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _done(),
        style: T.count(84),
        cursorColor: C.coral,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: '${widget.low}',
          hintStyle: T.count(84, color: const Color(0x2615141B)),
        ),
      ),
      const SizedBox(height: 8),
      Pill('Use this number', onTap: _n == null ? null : _done),
    ],
  );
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
