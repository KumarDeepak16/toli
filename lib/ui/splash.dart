import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import '../main.dart';
import 'art.dart';
import 'home.dart';
import 'profile.dart';
import 'theme.dart';

bool splashDone = false;

/// Also the native launch colour, in res/values/colors.xml.
const splashColor = Color(0xFF191824);

/// The three friends of the icon rise from below and hug, then the name. Everything is painted once and
/// only moved after that, so slow phones keep up.
class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: Calm.on.value ? 700 : 2300),
  );
  late final _name = CurvedAnimation(
    parent: _c,
    curve: const Interval(.30, .66, curve: Ease.out),
  );
  late final _line = CurvedAnimation(
    parent: _c,
    curve: const Interval(.42, .76, curve: Ease.out),
  );
  late final _hug = CurvedAnimation(
    parent: _c,
    curve: const Interval(.50, .66, curve: Ease.out),
  );
  late final _hills = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, .30, curve: Ease.out),
  );

  @override
  void initState() {
    super.initState();
    invited.addListener(_skip);
    _play();
  }

  /// Opened by an invite: straight to it, no show. Ends the wait on [_c] in [_play].
  void _skip() {
    if (invited.value != null) _c.value = 1;
  }

  Future<void> _play() async {
    // Home's pictures first, then two quiet frames, so nothing loads during the motion.
    await Gang.load();
    for (var i = 0; i < 2 && mounted; i++) {
      setState(() {});
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    if (invited.value == null) {
      Sound.play('intro', .9);
      await _c.forward().orCancel.catchError((_) {});
    }
    if (!mounted) return;
    splashDone = true;
    Navigator.of(context).pushReplacement(screen<void>(store.profile == null ? const ProfileEdit(first: true) : const Home()));
    WidgetsBinding.instance.addPostFrameCallback((_) => openInvite());
  }

  @override
  void dispose() {
    invited.removeListener(_skip);
    _name.dispose();
    _line.dispose();
    _hills.dispose();
    _hug.dispose();
    _c.dispose();
    super.dispose();
  }

  Widget _rise(Animation<double> a, Widget child) => FadeTransition(
    opacity: a,
    child: SlideTransition(
      position: Tween(begin: const Offset(0, .35), end: Offset.zero).animate(a),
      child: RepaintBoundary(child: child),
    ),
  );

  /// A soft spring: past the mark once by a few percent, then still.
  static double _spring(double p) => p >= 1 ? 1 : 1 - exp(-6 * p) * cos(6.5 * p);

  /// Moves a finished picture. [from] is when it starts, 0..1.
  Widget _pop(double from, double side, double lean, CustomPainter painter) => AnimatedBuilder(
    animation: _c,
    child: RepaintBoundary(
      child: CustomPaint(size: Size.square(side), painter: painter),
    ),
    builder: (_, child) {
      final s = Calm.on.value ? 1.0 : _spring(((_c.value - from) / .52).clamp(0, 1));
      return Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.translationValues(0, (1 - s) * side * 1.15, 0)
          ..rotateZ((1 - s) * lean)
          ..scaleByDouble(1 - (s - 1).clamp(0, 1) * .5, 1, 1, 1),
        child: child,
      );
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: splashColor,
    body: LayoutBuilder(
      builder: (_, b) {
        // Lifted a little, so the version line sits below the front smile.
        final side = min(b.maxWidth * 1.06, b.maxHeight * .54), lift = MediaQuery.paddingOf(context).bottom + 44;
        return Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: side + lift,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, .6), end: Offset.zero).animate(_hills),
                child: RepaintBoundary(child: CustomPaint(painter: _Glow(side))),
              ),
            ),
            Align(
              alignment: const Alignment(0, -.54),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _rise(_name, Text('toli', style: T.display(124, height: .95, color: C.paper))),
                  _rise(_line, Text('Your gang. Your games.', style: T.body(18, weight: 520, color: const Color(0xFFC9C6DC)))),
                ],
              ),
            ),
            Positioned(
              left: (b.maxWidth - side) / 2,
              bottom: lift,
              width: side,
              height: side,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  _pop(.06, side, -.10, const _Friend(0)),
                  _pop(.13, side, .10, const _Friend(1)),
                  _pop(.21, side, 0, const _Friend(2)),
                  ScaleTransition(
                    scale: Tween(begin: .92, end: 1.0).animate(_hug),
                    child: FadeTransition(
                      opacity: _hug,
                      child: RepaintBoundary(
                        child: CustomPaint(size: Size.square(side), painter: const _Hands()),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: FadeTransition(
                opacity: _line,
                child: Text(
                  'Version $appVersion\nby 1619.in',
                  textAlign: TextAlign.center,
                  style: T.body(14.5, weight: 620, color: const Color(0xD915141B)),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// The dark round ground of the icon.
class _Glow extends CustomPainter {
  const _Glow(this.side);
  final double side;
  @override
  void paint(Canvas c, Size s) => c.drawCircle(Offset(s.width / 2, side * 1.02), side * .62, Paint()..color = const Color(0xFF2B2940));

  @override
  bool shouldRepaint(_Glow o) => o.side != side;
}

/// One friend of the icon, longer at the foot so rising never shows an end.
class _Friend extends CustomPainter {
  const _Friend(this.i);
  final int i;
  @override
  void paint(Canvas c, Size s) {
    final (at, w, h, lean, color, faceY, k) = trio[i];
    c
      ..scale(s.width / 100)
      ..translate(at.dx, at.dy)
      ..rotate(lean)
      ..drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTWH(-w / 2, -h / 2, w, h + 40), topLeft: Radius.circular(w / 2), topRight: Radius.circular(w / 2)),
        Paint()..color = color,
      );
    drawFace(c, Offset(0, faceY), k);
  }

  @override
  bool shouldRepaint(_Friend o) => o.i != i;
}

/// The hug: a hand from each side on the front friend's shoulders.
class _Hands extends CustomPainter {
  const _Hands();
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 100);
    for (final (x, i) in const [(26.0, 0), (74.0, 1)]) {
      c.drawOval(Rect.fromCenter(center: Offset(x, 69), width: 15, height: 12), Paint()..color = trio[i].$5);
    }
  }

  @override
  bool shouldRepaint(_Hands o) => false;
}
