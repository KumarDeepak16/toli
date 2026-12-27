import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import 'about.dart';
import 'buddy.dart';
import 'history.dart';
import 'kit.dart';
import 'profile.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Widget _switch(IconData icon, Color c, String key, String title, String text, {bool or = true, VoidCallback? after}) => SettingRow(
    icon: icon,
    color: c,
    title: title,
    text: text,
    end: Toggle(store.flag(key, or: or), label: title, (v) {
      setState(() => store.setFlag(key, v));
      after?.call();
    }),
  );

  @override
  Widget build(BuildContext context) {
    final me = store.profile!;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const Bar('Settings'),
            Expanded(
              child: Fit(
                pad: const EdgeInsets.symmetric(horizontal: 16),
                child: ListView(
                  padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    Tap(
                      onTap: () async {
                        await Navigator.push(context, screen<void>(const ProfileEdit()));
                        setState(() {});
                      },
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(22, 14, 14, 14),
                        decoration: BoxDecoration(color: C.tint(C.looks[me.look[1] % 8], .7), borderRadius: BorderRadius.circular(30)),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(me.name, style: T.display(28)),
                                  const SizedBox(height: 4),
                                  Text('Change name or look', style: T.body(16)),
                                ],
                              ),
                            ),
                            Buddy(me.look, size: 92),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    _switch(SolarIconsBold.volumeLoud, C.mor, 'sound', 'Sounds', 'Taps, wins and warnings'),
                    _switch(SolarIconsBold.microphone, C.rani, 'voice', 'Voices', 'Oh no, shabash and the rest', after: () => Sound.say('shabash')),
                    _switch(SolarIconsBold.smartphoneVibration, C.mirch, 'haptics', 'Vibration', 'Small buzz on moves'),
                    _switch(SolarIconsBold.batteryHalf, C.tota, 'calm', 'Less motion', 'On by itself in battery saver', or: false, after: Calm.refresh),
                    const SizedBox(height: 14),
                    Tap(
                      onTap: () => Navigator.push(context, screen<void>(const AboutScreen())),
                      child: const SettingRow(
                        icon: SolarIconsBold.infoCircle,
                        color: C.ink,
                        title: 'About Toli',
                        text: 'Version $appVersion',
                        end: Icon(SolarIconsOutline.altArrowRight, size: 20),
                      ),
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
}

/// An Apple-style settings row: coloured icon tile, title, one line, a control.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.icon, required this.color, required this.title, required this.text, required this.end});
  final IconData icon;
  final Color color;
  final String title, text;
  final Widget end;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
    child: Row(
      children: [
        IconTile(icon, color),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: T.body(17, weight: 700)),
              Text(text, style: T.body(15, color: C.dim, height: 1.2)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        end,
      ],
    ),
  );
}

class IconTile extends StatelessWidget {
  const IconTile(this.icon, this.color, {super.key, this.size = 46});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: ShapeDecoration(
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(size * .32)),
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(color, C.paper, .3)!, color]),
      shadows: [BoxShadow(color: color.withValues(alpha: .28), blurRadius: 10, offset: const Offset(0, 4))],
    ),
    child: Icon(icon, size: size * .54, color: C.paper),
  );
}

void copyText(String s, String said) {
  Clipboard.setData(ClipboardData(text: s));
  toast(said, icon: SolarIconsBold.checkCircle);
}
