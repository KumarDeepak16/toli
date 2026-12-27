import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'theme.dart';

/// Anything that can be pressed: shrinks a little at once, clicks, buzzes.
class Tap extends StatefulWidget {
  const Tap({super.key, required this.child, this.onTap, this.onLong, this.sound = 'tap', this.label, this.scale = .96});
  final Widget child;
  final VoidCallback? onTap, onLong;
  final String? sound, label;
  final double scale;
  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;
  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null || widget.onLong != null;
    return Semantics(
      button: true,
      enabled: on,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapDown: on ? (_) => _set(true) : null,
        onTapCancel: () => _set(false),
        onTapUp: (_) => _set(false),
        onLongPress: widget.onLong,
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.sound != null) Sound.play(widget.sound!, .5);
                Buzz.light();
                widget.onTap!();
              },
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: _down ? const Duration(milliseconds: 90) : Ease.fast,
          curve: Ease.out,
          child: widget.child,
        ),
      ),
    );
  }
}

/// The one button. Soft, lit from above, standing on a darker foot; pressing
/// sinks it, like a real key.
class Pill extends StatefulWidget {
  const Pill(this.label, {super.key, this.icon, this.onTap, this.color = C.sun, this.busy = false, this.small = false, this.wide = true});
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color color;
  final bool busy, small, wide;
  @override
  State<Pill> createState() => _PillState();
}

class _PillState extends State<Pill> {
  bool _down = false;
  void _set(bool v) => mounted && _down != v ? setState(() => _down = v) : null;

  @override
  Widget build(BuildContext context) {
    final w = widget, off = w.onTap == null && !w.busy, on = w.onTap != null && !w.busy;
    final fg = w.color.computeLuminance() > .30 ? C.ink : C.paper;
    final deep = w.small ? 3.0 : 5.0, h = w.small ? 38.0 : 52.0, sunk = _down || off;
    return Semantics(
      button: true,
      enabled: on,
      label: w.label,
      excludeSemantics: true,
      onTap: on ? w.onTap : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => _set(true) : null,
        onTapCancel: () => _set(false),
        onTapUp: (_) => _set(false),
        onTap: !on
            ? null
            : () {
                Sound.play('tap', .5);
                Buzz.light();
                w.onTap!();
              },
        child: AnimatedOpacity(
          duration: Ease.fast,
          opacity: off ? .45 : 1,
          child: SizedBox(
            height: h + deep,
            width: w.wide ? double.infinity : null,
            child: AnimatedPadding(
              duration: _down ? const Duration(milliseconds: 60) : Ease.fast,
              curve: Ease.out,
              padding: EdgeInsets.only(top: sunk ? deep : 0, bottom: sunk ? 0 : deep),
              child: DecoratedBox(
                decoration: lit(w.color, radius: (w.small ? 38 : 52) / 2, depth: sunk ? 0 : deep),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: w.small ? 13 : 18),
                  child: Row(
                    mainAxisSize: w.wide ? MainAxisSize.max : MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (w.busy)
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.6, color: fg)),
                        )
                      else if (w.icon != null)
                        Padding(
                          padding: EdgeInsets.only(right: w.small ? 7 : 10),
                          child: Icon(w.icon, size: w.small ? 17 : 21, color: fg),
                        ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(w.label, maxLines: 1, style: T.body(w.small ? 14.5 : 17, color: fg, weight: 700, height: 1.1)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small round buttons joined into one pill, for tight headers.
class Group extends StatelessWidget {
  const Group(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: const Color(0xB3FFFFFF), borderRadius: BorderRadius.circular(22)),
    child: Padding(
      padding: const EdgeInsets.all(2),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}

/// Buttons inside a [Group] have no circle of their own.
const bare = Color(0x00FFFFFF);

/// A small light: is the room up, and in whose phone. Nothing in a CPU game,
/// where no server runs.
class ServerLight extends StatelessWidget {
  const ServerLight(this.room, {super.key});
  final Room room;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: room.net,
    builder: (_, net, _) {
      final (color, text) = switch (net) {
        Net.live => (C.green, room.isHost ? 'Server on' : 'Connected'),
        Net.opening || Net.joining => (C.sun, 'Connecting'),
        Net.reconnecting => (C.sun, 'Reconnecting'),
        Net.off => (null, ''),
        Net.lost || Net.closed => (C.coral, 'Server off'),
      };
      if (color == null) return const SizedBox();
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.body(12.5, weight: 560, color: C.dim, height: 1.15),
            ),
          ),
        ],
      );
    },
  );
}

/// Round icon button, 48 across so it is easy to hit.
class Dot extends StatelessWidget {
  const Dot(this.icon, this.label, {super.key, this.onTap, this.bg = const Color(0xB3FFFFFF), this.fg = C.ink, this.badge = 0, this.size = 46});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color bg, fg;
  final int badge;
  final double size;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: badge > 0 ? '$label, $badge new' : label,
    scale: .92,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Icon(icon, size: size * .46, color: fg),
        ),
        Positioned(
          right: -2,
          top: -2,
          child: AnimatedScale(
            scale: badge > 0 ? 1 : 0,
            duration: Ease.base,
            curve: Ease.pop,
            child: Container(
              constraints: const BoxConstraints(minWidth: 20),
              height: 20,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: C.coral,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: C.paper, width: 2),
              ),
              child: Text(badge > 99 ? '99' : '$badge', style: T.body(11, color: C.paper, weight: 800, height: 1)),
            ),
          ),
        ),
      ],
    ),
  );
}

/// A row of choices where the ink marker slides to the picked one.
class Choice extends StatelessWidget {
  const Choice(this.labels, this.picked, this.onPick, {super.key});
  final List<String> labels;
  final int picked;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: C.mist, borderRadius: BorderRadius.circular(26)),
    child: Stack(
      children: [
        AnimatedAlign(
          alignment: Alignment(labels.length == 1 ? 0 : -1 + 2 * picked / (labels.length - 1), 0),
          duration: Ease.base,
          curve: Ease.out,
          child: FractionallySizedBox(
            widthFactor: 1 / labels.length,
            child: Container(
              decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(22)),
            ),
          ),
        ),
        Row(
          children: [
            for (final (i, l) in labels.indexed)
              Expanded(
                child: Semantics(
                  selected: i == picked,
                  child: Tap(
                    onTap: () => onPick(i),
                    child: SizedBox.expand(
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: Ease.fast,
                          style: T.body(15, color: i == picked ? C.paper : C.ink, weight: 650, height: 1.1),
                          child: Text(l, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class Toggle extends StatelessWidget {
  const Toggle(this.on, this.onChange, {super.key, required this.label});
  final bool on;
  final ValueChanged<bool> onChange;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    toggled: on,
    child: Tap(
      onTap: () => onChange(!on),
      label: label,
      child: AnimatedContainer(
        duration: Ease.base,
        curve: Ease.out,
        width: 58,
        height: 34,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: on ? C.green : C.line, borderRadius: BorderRadius.circular(17)),
        child: AnimatedAlign(
          duration: Ease.base,
          curve: Ease.out,
          alignment: on ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 26,
            height: 26,
            decoration: const BoxDecoration(
              color: C.paper,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1))],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Bottom sheet with a grabber. Content decides its own height.
Future<R?> sheet<R>(BuildContext context, Widget Function(BuildContext) build, {Color color = C.paper}) => showModalBottomSheet<R>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  barrierColor: const Color(0x73101014),
  sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 200), curve: Cubic(.32, .72, 0, 1)),
  builder: (c) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
    child: Container(
      constraints: const BoxConstraints(maxWidth: 560),
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 5,
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(3)),
            ),
            Flexible(
              child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 14, 24, 20), child: build(c)),
            ),
          ],
        ),
      ),
    ),
  ),
);

/// Asks before something that cannot be undone. True only on a clear yes.
Future<bool> confirm(BuildContext context, String title, String text, String yes, {Color color = C.coral}) async =>
    await sheet<bool>(
      context,
      (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: T.display(26)),
          const SizedBox(height: 8),
          Text(text, style: T.body(17, color: C.dim)),
          const SizedBox(height: 24),
          Pill(yes, color: color, onTap: () => Navigator.pop(c, true)),
          const SizedBox(height: 10),
          Pill('Stay', color: C.paper, onTap: () => Navigator.pop(c, false)),
        ],
      ),
    ) ??
    false;

final toastKey = GlobalKey<ToasterState>();

/// Toli's own notification. Plain messages show an icon; people show their face.
void toast(
  String text, {
  String? title,
  IconData icon = SolarIconsOutline.infoCircle,
  Color color = C.ink,
  List<int>? look,
  VoidCallback? onTap,
  String? yes,
  String? no,
  ValueChanged<bool>? onAnswer,
}) => toastKey.currentState?._show(_Note(text, title, icon, color, look, onTap, yes, no, onAnswer));

class _Note {
  const _Note(this.text, this.title, this.icon, this.color, this.look, this.onTap, this.yes, this.no, this.onAnswer);
  final String text;
  final String? title, yes, no;
  final IconData icon;
  final Color color;
  final List<int>? look;
  final VoidCallback? onTap;

  /// Set for questions. They stay until answered or swiped away.
  final ValueChanged<bool>? onAnswer;
}

/// Shows one note at a time, dropping in from the top. A new one takes over in
/// place, except that a question is never pushed aside by small talk.
class Toaster extends StatefulWidget {
  const Toaster({super.key, required this.child});
  final Widget child;
  @override
  State<Toaster> createState() => ToasterState();
}

class ToasterState extends State<Toaster> {
  _Note _n = const _Note('', null, SolarIconsOutline.infoCircle, C.ink, null, null, null, null, null);
  bool _up = false;
  Timer? _hide;

  void _show(_Note n) {
    if (_up && _n.onAnswer != null && n.onAnswer == null) return;
    _hide?.cancel();
    setState(() {
      _n = n;
      _up = true;
    });
    if (n.onAnswer == null) _hide = Timer(Duration(milliseconds: 1900 + n.text.length * 32), close);
  }

  void close() {
    _hide?.cancel();
    if (mounted) setState(() => _up = false);
  }

  void _answer(bool v) {
    final f = _n.onAnswer;
    close();
    f?.call(v);
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      Positioned(
        top: MediaQuery.paddingOf(context).top + 6,
        left: 12,
        right: 12,
        child: IgnorePointer(
          ignoring: !_up,
          child: AnimatedSlide(
            offset: Offset(0, _up ? 0 : -1.7),
            duration: _up ? const Duration(milliseconds: 380) : Ease.base,
            curve: Ease.out,
            child: AnimatedOpacity(
              opacity: _up ? 1 : 0,
              duration: Ease.base,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: GestureDetector(
                    onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) < 0 ? (_n.onAnswer == null ? close() : _answer(false)) : null,
                    onTap: _n.onAnswer != null
                        ? null
                        : () {
                            close();
                            _n.onTap?.call();
                          },
                    child: Semantics(liveRegion: true, child: _card()),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _card() => Glass(
    radius: 26,
    blur: true,
    fill: .82,
    pad: const EdgeInsets.fromLTRB(9, 9, 12, 9),
    child: Row(
      children: [
        if (_n.look case final l?)
          Buddy(l, size: 46, alive: false)
        else
          Container(
            width: 42,
            height: 42,
            decoration: ShapeDecoration(
              shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(14)),
              color: _n.color,
            ),
            child: Icon(_n.icon, size: 22, color: C.paper),
          ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_n.title case final t?) Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(15, weight: 700, height: 1.2)),
              Text(
                _n.text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: T.body(15, color: _n.title == null ? C.ink : C.dim, weight: _n.title == null ? 600 : 480, height: 1.2),
              ),
            ],
          ),
        ),
        if (_n.onAnswer != null) ...[
          const SizedBox(width: 8),
          Pill(_n.no ?? 'Not now', small: true, wide: false, color: C.paper, onTap: () => _answer(false)),
          const SizedBox(width: 6),
          Pill(_n.yes ?? 'Yes', small: true, wide: false, onTap: () => _answer(true)),
        ],
      ],
    ),
  );
}

/// Slides and fades in once, a little later for each [index].
class Rise extends StatefulWidget {
  const Rise({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;
  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin {
  late final _wait = min(widget.index, 8) * 45;
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 380 + _wait),
  )..forward();
  late final _t = CurvedAnimation(
    parent: _c,
    curve: Interval(_wait / (380 + _wait), 1, curve: Ease.out),
  );
  @override
  void dispose() {
    _t.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _t,
    child: Calm.on.value
        ? widget.child
        : SlideTransition(
            position: Tween(begin: const Offset(0, .12), end: Offset.zero).animate(_t),
            child: widget.child,
          ),
  );
}

class _Bit {
  _Bit(Random r)
    : x = r.nextDouble(),
      dx = (r.nextDouble() - .5) * .7,
      up = .55 + r.nextDouble() * .6,
      spin = (r.nextDouble() - .5) * 16,
      size = 6 + r.nextDouble() * 9,
      shape = r.nextInt(3),
      color = C.looks[r.nextInt(7)];
  final double x, dx, up, spin, size;
  final int shape;
  final Color color;
}

/// One burst, then it is gone. Skipped with calm motion.
/// One big word that slams onto the screen, stays a moment and fades.
class Slam extends StatefulWidget {
  const Slam(this.word, this.color, {super.key});
  final String word;
  final Color color;
  @override
  State<Slam> createState() => _SlamState();
}

class _SlamState extends State<Slam> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700))..forward();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _c,
      child: RepaintBoundary(
        child: Transform.rotate(
          angle: -.09,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 12),
            decoration: lit(widget.color, radius: 30, depth: 7),
            child: Text(widget.word, style: T.display(66, color: C.paper)),
          ),
        ),
      ),
      builder: (_, child) {
        final t = _c.value, land = (t / .16).clamp(0.0, 1.0), gone = ((t - .72) / .28).clamp(0.0, 1.0);
        final wob = t > .16 && t < .5 && !Calm.on.value ? sin((t - .16) * 70) * (.5 - t) * .16 : 0.0;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (land == 1 && t < .5 && !Calm.on.value) Positioned.fill(child: CustomPaint(painter: _Rays((t - .16) / .34, widget.color))),
            Opacity(
              opacity: land * (1 - gone),
              child: Transform.rotate(
                angle: wob,
                child: Transform.scale(scale: Calm.on.value ? 1 : 2.2 - 1.2 * Curves.easeInCubic.transform(land) - gone * .15, child: child),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Rays extends CustomPainter {
  _Rays(this.t, this.color);
  final double t;
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero),
        p = Curves.easeOutCubic.transform(t.clamp(0, 1)),
        ink = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 9 * (1 - t)
          ..color = color;
    for (var i = 0; i < 14; i++) {
      final d = Offset.fromDirection(i * pi / 7 + .2);
      c.drawLine(o + Offset(d.dx * 1.35, d.dy) * (90 + 60 * p), o + Offset(d.dx * 1.35, d.dy) * (110 + 120 * p), ink);
    }
  }

  @override
  bool shouldRepaint(_Rays o) => o.t != t;
}

/// Shakes its child once whenever [on] turns true.
class Shake extends StatefulWidget {
  const Shake({super.key, required this.on, required this.child});
  final bool on;
  final Widget child;
  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: 1);
  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && !Calm.on.value) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (_, child) => Transform.translate(offset: Offset(sin(_c.value * pi * 7) * (1 - _c.value) * 11, 0), child: child),
  );
}

class Confetti extends StatefulWidget {
  const Confetti({super.key});
  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  final _bits = [for (var i = 0; i < 54; i++) _Bit(Random())];
  @override
  void initState() {
    super.initState();
    if (!Calm.on.value) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _ConfettiPainter(_c, _bits)),
    ),
  );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t, this.bits) : super(repaint: t);
  final Animation<double> t;
  final List<_Bit> bits;
  @override
  void paint(Canvas canvas, Size size) {
    if (t.value == 0 || t.value == 1) return;
    final s = t.value * 2.4;
    final p = Paint();
    for (final b in bits) {
      final y = 1.02 - b.up * s * 1.15 + .62 * s * s;
      if (y > 1.1) continue;
      p.color = b.color.withValues(alpha: ((1 - t.value) * 4).clamp(0, 1));
      canvas
        ..save()
        ..translate((b.x + b.dx * s * .5) * size.width, y * size.height)
        ..rotate(b.spin * s * .5);
      switch (b.shape) {
        case 0:
          canvas.drawCircle(Offset.zero, b.size / 2, p);
        case 1:
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: b.size * 1.5, height: b.size * .6), const Radius.circular(3)),
            p,
          );
        default:
          canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: b.size * .6), 0, pi, true, p);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}

/// Time left as a shrinking ring with seconds inside. Ticks for the last five.
class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.endsAt, required this.span, this.size = 48, this.loud = true});
  final DateTime endsAt;
  final Duration span;
  final double size;
  final bool loud;
  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _t;
  int _secs = -1;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    if (old.endsAt != widget.endsAt) _tick();
  }

  void _tick() {
    _t?.cancel();
    final ms = widget.endsAt.difference(DateTime.now()).inMilliseconds;
    final s = max(0, (ms / 1000).ceil());
    if (s != _secs) {
      if (widget.loud && _secs > 0 && s <= 5 && s > 0) {
        Sound.play('tick', .7);
        Buzz.light();
      }
      setState(() => _secs = s);
    }
    if (ms > 0) _t = Timer(Duration(milliseconds: ms % 1000 + 5), _tick);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final part = widget.span.inMilliseconds == 0 ? 0.0 : _secs * 1000 / widget.span.inMilliseconds;
    final hot = _secs <= 5;
    return Semantics(
      label: '$_secs seconds left',
      excludeSemantics: true,
      child: AnimatedScale(
        scale: hot && _secs > 0 && _secs.isOdd ? 1.12 : 1,
        duration: Ease.base,
        curve: Ease.out,
        child: SizedBox.square(
          dimension: widget.size,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: part.clamp(0, 1)),
            duration: Calm.on.value ? Duration.zero : const Duration(milliseconds: 950),
            builder: (_, v, child) => CustomPaint(
              painter: _Dial(v, hot: hot),
              child: child,
            ),
            child: Center(
              child: Text('$_secs', style: T.count(widget.size * .38, color: C.paper)),
            ),
          ),
        ),
      ),
    );
  }
}

/// A dark dial with a bright band that runs out; it turns red for the last seconds.
class _Dial extends CustomPainter {
  _Dial(this.left, {required this.hot});
  final double left;
  final bool hot;

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), r = s.width / 2, w = r * .17, ring = Rect.fromCircle(center: o, radius: r - w * 1.15);
    Paint band(Color x) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w
      ..color = x;
    c
      ..drawCircle(o + Offset(0, r * .08), r, Paint()..color = const Color(0x26000000))
      ..drawCircle(o, r, Paint()..color = hot ? C.coral : C.ink)
      ..drawArc(ring, 0, 2 * pi, false, band(const Color(0x2EFFFFFF)));
    if (left <= 0) return;
    final end = -pi / 2 + 2 * pi * left;
    c
      ..drawArc(ring, -pi / 2, 2 * pi * left, false, band(hot ? C.paper : C.sun))
      ..drawCircle(o + Offset.fromDirection(end, ring.width / 2), w * .82, Paint()..color = C.paper);
  }

  @override
  bool shouldRepaint(_Dial o) => o.left != left || o.hot != hot;
}

/// Lets a small phone scroll while a big one stays centred.
class Fit extends StatelessWidget {
  const Fit({super.key, required this.child, this.pad = const EdgeInsets.symmetric(horizontal: 24)});
  final Widget child;
  final EdgeInsets pad;
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(padding: pad, child: child),
    ),
  );
}

const darkBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  systemNavigationBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarContrastEnforced: false,
);
