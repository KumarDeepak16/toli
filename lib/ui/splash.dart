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

  Widget _hill(BoxConstraints b, int i, double top, Color color) => Positioned(
    left: 0,
    right: 0,
    top: b.maxHeight * top,
    height: b.maxHeight * (1 - top),
    child: SlideTransition(
      position: Tween(begin: Offset(0, .5 - i * .2), end: Offset.zero).animate(_hills),
      child: RepaintBoundary(
        child: CustomPaint(painter: _Hill(color, flip: i == 1)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: splashColor,
    body: LayoutBuilder(
      builder: (_, b) {
        final w = min(b.maxWidth, 520.0);
        return Stack(
          children: [
            _hill(b, 0, .60, const Color(0xFF26243A)),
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
            Positioned(
              left: (b.maxWidth - w) / 2,
              width: w,
              top: b.maxHeight * .76 + 34 - w * .355,
              child: Gang(Calm.on.value ? kAlwaysCompleteAnimation : _c, entrance: true),
            ),
            // In front, and there first: their cut edges never show.
            _hill(b, 1, .76, const Color(0xFF343150)),
          ],
        );
      },
    ),
  );
}

class _Hill extends CustomPainter {
  const _Hill(this.color, {required this.flip});
  final Color color;
  final bool flip;
  @override
  void paint(Canvas c, Size s) {
    if (flip) {
      c
        ..translate(s.width, 0)
        ..scale(-1, 1);
    }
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
  bool shouldRepaint(_Hill o) => false;
}
