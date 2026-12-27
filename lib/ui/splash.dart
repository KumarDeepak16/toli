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

/// The gang rises into place, then the name. Everything is painted once and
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
  late final _hills = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, .30, curve: Ease.out),
  );

  @override
  void initState() {
    super.initState();
    _play();
  }

  Future<void> _play() async {
    // Pictures first, then two quiet frames, so nothing loads during the motion.
    await Gang.load();
    for (var i = 0; i < 2 && mounted; i++) {
      setState(() {});
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    Sound.play('intro', .9);
    await _c.forward().orCancel.catchError((_) {});
    if (!mounted) return;
    splashDone = true;
    Navigator.of(context).pushReplacement(screen<void>(store.profile == null ? const ProfileEdit(first: true) : const Home()));
    WidgetsBinding.instance.addPostFrameCallback((_) => openInvite());
  }

  @override
  void dispose() {
    _name.dispose();
    _line.dispose();
    _hills.dispose();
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

  Widget _hill(BoxConstraints b, double top, double late, CustomPainter painter) => Positioned(
    left: 0,
    right: 0,
    top: top,
    height: b.maxHeight - top,
    child: SlideTransition(
      position: Tween(begin: Offset(0, late), end: Offset.zero).animate(_hills),
      child: RepaintBoundary(child: CustomPaint(painter: painter)),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: splashColor,
    body: LayoutBuilder(
      builder: (_, b) {
        final w = min(b.maxWidth, 520.0), crest = b.maxHeight * .73;
        final beat = Calm.on.value ? kAlwaysCompleteAnimation : _c;
        Widget gang({required bool front}) => Positioned(
          left: (b.maxWidth - w) / 2,
          width: w,
          // The crest crosses the hoodies just above where their pictures end.
          top: crest - w * .385,
          child: Gang(beat, entrance: true, front: front),
        );
        return Stack(
          children: [
            _hill(b, b.maxHeight * .60, .5, const _Wave(Color(0xFF26243A))),
            Align(
              alignment: const Alignment(0, -.46),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _rise(_name, Text('toli', style: T.display(124, height: .95, color: C.paper))),
                  _rise(_line, Text('Your gang. Your games.', style: T.body(18, weight: 520, color: const Color(0xFFC9C6DC)))),
                ],
              ),
            ),
            gang(front: false),
            _hill(b, crest, .3, _Dome(const Color(0xFF343150), w * .05)),
            gang(front: true),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: FadeTransition(
                opacity: _line,
                child: Text(
                  'Version $appVersion\nby 1619.in',
                  textAlign: TextAlign.center,
                  style: T.body(14.5, weight: 540, color: const Color(0xFFB9B5D0)),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Wave extends CustomPainter {
  const _Wave(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    c.drawPath(
      Path()
        ..moveTo(0, 34)
        ..cubicTo(s.width * .30, -40, s.width * .58, 62, s.width, 0)
        ..lineTo(s.width, s.height + 2)
        ..lineTo(0, s.height + 2)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_Wave o) => false;
}

/// A wide, even hill: highest in the middle, [drop] lower at the sides.
class _Dome extends CustomPainter {
  const _Dome(this.color, this.drop);
  final Color color;
  final double drop;
  @override
  void paint(Canvas c, Size s) => c.drawPath(
    Path()
      ..moveTo(0, drop)
      ..quadraticBezierTo(s.width / 2, -drop, s.width, drop)
      ..lineTo(s.width, s.height + 2)
      ..lineTo(0, s.height + 2)
      ..close(),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_Dome o) => o.drop != drop;
}
