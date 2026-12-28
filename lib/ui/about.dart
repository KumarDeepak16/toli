import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app.dart';
import '../core/usage.dart';
import '../net/code.dart';
import 'art.dart';
import 'buddy.dart';
import 'kit.dart';
import 'settings.dart';
import 'theme.dart';

const repo = 'https://github.com/KumarDeepak16/toli';

Future<void> openLink(String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok) copyText(url, 'No browser found, so the link is copied');
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static Widget _brand(String name) => Image.asset('assets/brand/$name.png', width: 21);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Backdrop(
      C.sun,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const Bar('About'),
            Expanded(
              child: Fit(
                pad: const EdgeInsets.symmetric(horizontal: 16),
                child: ListView(
                  padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    const Center(child: Prop('logo', size: 200)),
                    const SizedBox(height: 6),
                    Text('toli', textAlign: TextAlign.center, style: T.display(64, height: 1)),
                    Text(
                      'Hindi for your own little gang',
                      textAlign: TextAlign.center,
                      style: T.body(16, color: C.dim),
                    ),
                    const SizedBox(height: 22),
                    Rise(
                      index: 1,
                      child: Glass(
                        radius: 32,
                        glow: C.pink,
                        pad: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ClipOval(child: Image.asset('assets/brand/deepak.webp', width: 68, height: 68, semanticLabel: 'Deepak Kumar')),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Deepak Kumar', style: T.display(24)),
                                      Text('Designed and built Toli', style: T.body(15, color: C.dim)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'The best games I remember needed a pen, a torn notebook page and friends sitting too close. '
                              'Toli is that page. No sign up, no ads, nobody in the middle. Just your phones, talking to each other.',
                              style: T.body(17, height: 1.45),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Rise(index: 2, child: _Dedication()),
                    const SizedBox(height: 12),
                    Rise(
                      index: 3,
                      child: Glass(
                        radius: 30,
                        pad: const EdgeInsets.fromLTRB(14, 6, 18, 6),
                        child: Column(
                          children: [
                            for (final (icon, color, title, text, url) in [
                              (const Icon(SolarIconsBold.gamepad, size: 23, color: C.paper), C.sun, 'Get Toli', Uri.parse(site).host, site),
                              (const Icon(SolarIconsBold.global, size: 23, color: C.paper), C.green, 'Website', '1619.in', 'https://1619.in/'),
                              (_brand('linkedin'), const Color(0xFF0A66C2), 'LinkedIn', 'deepakkumar1916', 'https://www.linkedin.com/in/deepakkumar1916/'),
                              (_brand('github'), C.ink, 'GitHub', 'KumarDeepak16', 'https://github.com/KumarDeepak16'),
                              (const Icon(SolarIconsBold.heart, size: 23, color: C.paper), C.pink, 'Open source', 'Read it, fix it, make it yours', repo),
                            ])
                              Tap(
                                onTap: () => openLink(url),
                                child: SettingRow(
                                  tile: Tile(color, size: 42, child: icon),
                                  title: title,
                                  text: text,
                                  end: const Icon(SolarIconsOutline.arrowRightUp, size: 20),
                                ),
                              ),
                            Tap(
                              onTap: () => showPrivacy(context),
                              child: const SettingRow(
                                icon: SolarIconsBold.shieldCheck,
                                color: C.blue,
                                title: 'Your data',
                                text: 'What stays, what travels, who sees it',
                                end: Icon(SolarIconsOutline.altArrowRight, size: 20),
                              ),
                            ),
                            Tap(
                              onTap: () => showLicensePage(context: context, applicationName: 'Toli', applicationVersion: appVersion),
                              child: const SettingRow(
                                icon: SolarIconsBold.documentText,
                                color: C.sun,
                                title: 'Licences',
                                text: 'Toli is MIT. Thanks to all it stands on',
                                end: Icon(SolarIconsOutline.altArrowRight, size: 20),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Version $appVersion',
                      textAlign: TextAlign.center,
                      style: T.body(14, color: C.dim),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// For Dumbo. Tap for a little love.
class _Dedication extends StatefulWidget {
  const _Dedication();
  @override
  State<_Dedication> createState() => _DedicationState();
}

class _DedicationState extends State<_Dedication> {
  Mood _mood = Mood.idle;
  int _burst = 0;

  @override
  Widget build(BuildContext context) => Tap(
    sound: 'join',
    label: 'Dedicated to my Dumbo',
    onTap: () => setState(() {
      _mood = _mood == Mood.love ? Mood.cheer : Mood.love;
      _burst++;
    }),
    child: Glass(
      radius: 32,
      glow: C.blue,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 10, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Dedicated to', style: T.body(15, color: C.dim)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('my Dumbo', style: T.display(38)),
                      ),
                    ],
                  ),
                ),
                Buddy(const [dumbo, 3, 6, 1, 0], size: 168, disc: false, mood: _mood),
              ],
            ),
          ),
          if (_burst > 0) Positioned.fill(child: Confetti(Party.confetti, key: ValueKey(_burst))),
        ],
      ),
    ),
  );
}

Future<void> showPrivacy(BuildContext context) => sheet<void>(
  context,
  (_) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Your data', style: T.display(28)),
      const SizedBox(height: 4),
      Text('Toli has no account, and your games and chats never reach us.', style: T.body(16, color: C.dim)),
      const SizedBox(height: 10),
      for (final (icon, color, title, text) in [
        const (SolarIconsBold.smartphone, C.green, 'Stays on this phone', 'Your player, results, chats and files. Clear them any time in Stats.'),
        const (
          SolarIconsBold.lockKeyhole,
          C.blue,
          'Sealed between phones',
          'Moves, chat, files and voice are encrypted and go straight to the phones in your room. The host phone passes chat and files on.',
        ),
        const (
          SolarIconsBold.global,
          C.violet,
          'When you play over the internet',
          'Public relay and STUN servers help the phones find each other. They see your IP address, never the room code, your name or what you say.',
        ),
        const (
          SolarIconsBold.microphone,
          C.coral,
          'Microphone',
          'Only on while the button is red, and only for friends who say yes. It turns off when you leave the app.',
        ),
        const (
          SolarIconsBold.downloadMinimalistic,
          C.sky,
          'Updates',
          'On start, Toli asks GitHub if there is a newer version. GitHub sees your IP address, nothing about you.',
        ),
        if (Usage.url.isEmpty)
          const (SolarIconsBold.eyeClosed, C.ink, 'No tracking', 'No ads, no analytics, no crash reports.')
        else
          const (
            SolarIconsBold.chart,
            C.ink,
            'How Toli is used',
            'If you allow it: a random number for this phone, your player name, country, Android and app version, and how long and which games you play each day. It goes to a Google Sheet only the maker reads. Turn it off in Settings. No ads.',
          ),
      ])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tile(color, size: 42, child: Icon(icon, size: 23, color: C.paper)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: T.body(16, weight: 650)),
                    Text(text, style: T.body(15, color: C.dim, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  ),
);
