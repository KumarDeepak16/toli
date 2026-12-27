import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import '../main.dart';
import 'buddy.dart';
import 'home.dart';
import 'profile.dart';
import 'theme.dart';

bool splashDone = false;

/// Also the native launch colour, in res/values/colors.xml.
const splashColor = Color(0xFF191824);

/// The three friends drop in, squash, settle and blink. The name rises behind them.
class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: Calm.on.value ? 500 : 1750),
  );

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (!mounted) return;
      splashDone = true;
      Navigator.of(context).pushReplacement(screen<void>(store.profile == null ? const ProfileEdit(first: true) : const Home()));
      WidgetsBinding.instance.addPostFrameCallback((_) => openInvite());
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: splashColor,
    body: LayoutBuilder(
      builder: (_, b) {
        final side = min(b.maxWidth * .84, b.maxHeight * .5);
        return AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: SplashPainter(Calm.on.value ? 1 : _c.value))),
              Align(
                alignment: const Alignment(0, -.56),
                child: Builder(
                  builder: (_) {
                    final t = Ease.out.transform(((_c.value - .34) / .34).clamp(0, 1));
                    return Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, 40 * (1 - t)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('toli', style: T.display(118, height: .95, color: C.paper)),
                            Text('Your gang. Your games.', style: T.body(18, weight: 520, color: const Color(0xFFC9C6DC))),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Align(
                alignment: const Alignment(0, .72),
                child: SizedBox.square(dimension: side, child: _friends(side)),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _friends(double side) {
    if (Calm.on.value) return RawImage(image: Art.of('logo'));
    final t = ((_c.value - .06) / .52).clamp(0.0, 1.0);
    // Falls for the first part, then bounces like jelly.
    final fall = t < .42 ? 1 - pow(t / .42, 2).toDouble() : 0.0;
    final squash = t < .42 ? -.05 * (1 - fall) : sin((t - .42) / .58 * pi * 3.2) * pow(max(0, 1 - (t - .42) / .58), 1.6) * .17;
    return Transform(
      alignment: Alignment.bottomCenter,
      transform: Matrix4.translationValues(0, -fall * side * 1.9, 0)..scaleByDouble(1 + squash, 1 - squash, 1, 1),
      child: RawImage(image: Art.of('logo'), filterQuality: FilterQuality.medium),
    );
  }
}

/// Night, with two flat hills rolling up. Same ground as the app icon.
class SplashPainter extends CustomPainter {
  SplashPainter(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawColor(splashColor, BlendMode.src);
    for (final (i, (h, a, c)) in const [(.60, .05, Color(0xFF26243A)), (.76, -.045, Color(0xFF343150))].indexed) {
      final k = Ease.out.transform(((t - i * .08) / .5).clamp(0, 1)), y = s.height * (h + (1 - k) * .45), d = s.height * a;
      canvas.drawPath(
        Path()
          ..moveTo(0, y + d)
          ..cubicTo(s.width * .30, y - d * 1.8, s.width * .58, y + d * 2, s.width, y - d)
          ..lineTo(s.width, s.height)
          ..lineTo(0, s.height)
          ..close(),
        Paint()..color = c,
      );
    }
  }

  @override
  bool shouldRepaint(SplashPainter o) => o.t != t;
}
