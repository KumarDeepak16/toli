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
                    const SizedBox(height: 10),
                    const Center(child: LiveIcon()),
                    const SizedBox(height: 14),
                    Text('toli', textAlign: TextAlign.center, style: T.display(64, height: 1)),
                    Text(
                      'Hindi for your own little gang',
                      textAlign: TextAlign.center,
                      style: T.body(16, color: C.dim),
                    ),
                    const SizedBox(height: 22),
                    const Rise(index: 1, child: _Maker()),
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

/// Who made it, why, and for whom. Tap Dumbo for a little love.
class _Maker extends StatefulWidget {
  const _Maker();
  @override
  State<_Maker> createState() => _MakerState();
}

class _MakerState extends State<_Maker> {
  Mood _mood = Mood.happy;
  int _burst = 0;

  static const _night = Color(0xFF1E1C2B), _soft = Color(0xFFB9B5CF);

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(34),
    child: ColoredBox(
      color: _night,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: 'I made a phone app to get my friends ',
                        children: [
                          TextSpan(
                            text: 'off their phones.',
                            style: T.display(29, color: C.sun, height: 1.16),
                          ),
                        ],
                      ),
                      style: T.display(29, color: C.paper, height: 1.16),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'It works, mostly. One round in, someone is shouting at a die, someone is drawing a potato and calling it a mango, '
                      'and whatever was heavy that day is suddenly not. No sign up, no ads. Just timepass, the good kind.',
                      style: T.body(16.5, color: _soft, height: 1.45),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        ClipOval(child: Image.asset('assets/brand/deepak.webp', width: 48, height: 48, semanticLabel: 'Deepak Kumar')),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Deepak Kumar', style: T.body(17, weight: 700, color: C.paper, height: 1.2)),
                              Text('Designed it, built it, still loses at Ludo', style: T.body(14, color: _soft, height: 1.25)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Tap(
                sound: 'join',
                label: 'Dedicated to my Dumbo',
                onTap: () => setState(() {
                  _mood = _mood == Mood.love ? Mood.cheer : Mood.love;
                  _burst++;
                }),
                child: Container(
                  margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  padding: const EdgeInsets.only(left: 18, right: 4),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF3C63D8), Color(0xFF7FB4FF)]),
                    borderRadius: BorderRadius.circular(27),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Dedicated to', style: T.body(14, color: const Color(0xD9FFFFFF), height: 1.2)),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('my Dumbo', style: T.display(34, color: C.paper)),
                            ),
                            Text('Player one. Always.', style: T.body(14, color: const Color(0xD9FFFFFF), height: 1.3)),
                          ],
                        ),
                      ),
                      Buddy(const [dumbo, 3, 6, 1, 0], size: 138, disc: false, mood: _mood),
                    ],
                  ),
                ),
              ),
            ],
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
          'Moves, chat, files and voice are encrypted for the phones in your room. The host phone passes chat and files on.',
        ),
        const (
          SolarIconsBold.global,
          C.violet,
          'When you play over the internet',
          'Public servers help the phones find each other, ring at a friend by tag, and carry the sealed game where no direct line is possible. They see your IP address, never the room code, your name or what you say.',
        ),
        const (
          SolarIconsBold.usersGroupRounded,
          C.green,
          'Adda',
          'While Toli is open, anyone can see your player name and face on the Adda page and ask you to play. You say yes or no. Your tag is not shown. Turn it off there with one switch.',
        ),
        const (
          SolarIconsBold.microphone,
          C.coral,
          'Microphone',
          'Only on while the button is red, and only for friends who say yes. It turns off when you leave the app.',
        ),
        const (
          SolarIconsBold.play,
          C.ink,
          'Songs from YouTube',
          'Only while the room plays one, this phone loads it from YouTube. YouTube then sees your IP address and what is played, under its own terms.',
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
            'A new phone is counted once: its country, model, Android and app version and a random number, no name. If you allow more: your player name, and how long and which games you play each day. It goes to a Google Sheet only the maker reads. Turn it off in Settings. No ads.',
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
