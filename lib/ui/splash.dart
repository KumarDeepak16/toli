import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import '../main.dart';
import 'art.dart';
import 'home.dart';
import 'profile.dart';
import 'theme.dart';

bool splashDone = false;

/// Three friends pop up, then the name. Under a second and a half.
class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: Calm.on.value ? 500 : 1350),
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
    backgroundColor: C.genda,
    body: Stack(
      children: [
        Positioned.fill(
          top: null,
          child: AspectRatio(
            aspectRatio: 1,
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => CustomPaint(painter: LogoPainter(t: Calm.on.value ? 1 : (_c.value * 1.35).clamp(0, 1), ground: false)),
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: const Alignment(0, -.62),
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, child) {
                final t = Ease.out.transform(((_c.value - .3) / .5).clamp(0, 1));
                return Opacity(
                  opacity: t,
                  child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child),
                );
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('toli', style: T.display(112, height: .9)),
                  const SizedBox(height: 4),
                  Text('Your gang. Your games.', style: T.body(19, weight: 600)),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
