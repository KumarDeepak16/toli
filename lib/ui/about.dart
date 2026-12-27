import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app.dart';
import 'art.dart';
import 'buddy.dart';
import 'history.dart';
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

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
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
                  Rise(
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: C.genda, borderRadius: BorderRadius.circular(34)),
                      child: Column(
                        children: [
                          const SizedBox(height: 24),
                          Text('toli', style: T.display(76, height: .9)),
                          Text('Hindi for your own little gang.', style: T.body(17, weight: 600)),
                          SizedBox(
                            height: 170,
                            width: 240,
                            child: FittedBox(
                              fit: BoxFit.cover,
                              alignment: const Alignment(0, -.45),
                              clipBehavior: Clip.hardEdge,
                              child: CustomPaint(size: const Size.square(100), painter: LogoPainter(ground: false)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Rise(
                    index: 1,
                    child: Row(
                      children: [
                        const Buddy([0, 4, 0, 0, 5, 2], size: 92, mood: Mood.happy),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Deepak Kumar', style: T.display(27)),
                              const SizedBox(height: 2),
                              Text('Designed and built Toli', style: T.body(17, color: C.dim)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Rise(
                    index: 2,
                    child: Text(
                      'The best games I remember needed a pen, a torn notebook page and friends sitting too close. Toli is that page. '
                      'No sign up, no ads, nobody in the middle. Just your phones, talking to each other.',
                      style: T.body(19, weight: 480, height: 1.42),
                    ),
                  ),
                  const SizedBox(height: 22),
                  for (final (i, (icon, color, title, text, url)) in const [
                    (SolarIconsBold.global, C.mor, 'Website', '1619.in', 'https://1619.in/'),
                    (SolarIconsBold.userRounded, C.aasman, 'LinkedIn', 'deepakkumar1916', 'https://www.linkedin.com/in/deepakkumar1916/'),
                    (SolarIconsBold.code, C.ink, 'GitHub', 'KumarDeepak16', 'https://github.com/KumarDeepak16'),
                    (SolarIconsBold.heart, C.rani, 'Open source', 'Read it, fix it, make it yours', repo),
                  ].indexed)
                    Rise(
                      index: 3 + i,
                      child: Tap(
                        onTap: () => openLink(url),
                        child: SettingRow(icon: icon, color: color, title: title, text: text, end: const Icon(SolarIconsOutline.arrowRightUp, size: 20)),
                      ),
                    ),
                  Tap(
                    onTap: () => showLicensePage(context: context, applicationName: 'Toli', applicationVersion: appVersion),
                    child: const SettingRow(
                      icon: SolarIconsBold.documentText,
                      color: C.genda,
                      title: 'Licences',
                      text: 'Toli is MIT. Thanks to everyone it stands on',
                      end: Icon(SolarIconsOutline.altArrowRight, size: 20),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: Text('Version $appVersion', style: T.body(15, color: C.dim)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
