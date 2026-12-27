import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../net/code.dart';
import '../net/room.dart';
import 'invite.dart';
import 'kit.dart';
import 'rules.dart';
import 'settings.dart';
import 'theme.dart';

/// The three dots: switches on top, then what else can be done here.
class MoreDot extends StatelessWidget {
  const MoreDot(this.room, {super.key, this.kind, required this.onLeave, this.size = 46});
  final Room room;

  /// The game on screen, for its rules.
  final String? kind;
  final VoidCallback onLeave;
  final double size;

  Future<void> _open(BuildContext context) async {
    final pick = await sheet<String>(
      context,
      (c) => Column(
        children: [
          const QuickSwitches(),
          const SizedBox(height: 14),
          for (final (key, icon, color, title, text) in [
            if (kind != null) ('rules', SolarIconsOutline.questionCircle, C.blue, 'How to play', 'Short rules, read out loud if you like'),
            if (room.net.value == Net.live) ('invite', SolarIconsBold.userPlus, C.green, 'Invite friends', 'Link, QR or code ${prettyCode(room.code)}'),
            (
              'leave',
              SolarIconsOutline.logout,
              C.coral,
              kind == null ? 'Leave the room' : 'Leave the game',
              room.isHost ? 'Your phone runs this room' : 'The others play on',
            ),
          ])
            Tap(
              onTap: () => Navigator.pop(c, key),
              child: SettingRow(icon: icon, color: color, title: title, text: text, end: const Icon(SolarIconsOutline.altArrowRight, size: 20)),
            ),
        ],
      ),
    );
    if (!context.mounted) return;
    switch (pick) {
      case 'rules':
        showRules(context, kind!);
      case 'invite':
        showInvite(context, room);
      case 'leave':
        onLeave();
    }
  }

  @override
  Widget build(BuildContext context) => Dot(SolarIconsBold.menuDots, 'More', size: size, bg: bare, onTap: () => _open(context));
}

/// The switches people reach for in the middle of a game. Same ones as in Settings.
class QuickSwitches extends StatefulWidget {
  const QuickSwitches({super.key});
  @override
  State<QuickSwitches> createState() => _QuickSwitchesState();
}

class _QuickSwitchesState extends State<QuickSwitches> {
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (key, icon, color, label) in const [
        ('sound', SolarIconsBold.volumeLoud, C.blue, 'Sounds'),
        ('voice', SolarIconsBold.soundwave, C.pink, 'Voices'),
        ('numbers', SolarIconsBold.hashtagSquare, C.violet, 'Numbers'),
        ('haptics', SolarIconsBold.smartphoneVibration, C.coral, 'Vibration'),
      ])
        Expanded(
          child: Semantics(
            toggled: store.flag(key),
            child: Tap(
              label: label,
              onTap: () => setState(() => store.setFlag(key, !store.flag(key))),
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: Ease.base,
                    width: 56,
                    height: 56,
                    decoration: lit(store.flag(key) ? color : C.mist, radius: 20, depth: store.flag(key) ? 4 : 0),
                    child: Icon(icon, size: 26, color: store.flag(key) ? C.paper : const Color(0x6615141B)),
                  ),
                  const SizedBox(height: 9),
                  Text(label, style: T.body(13.5, weight: 620, height: 1.1)),
                  Text(store.flag(key) ? 'On' : 'Off', style: T.body(12.5, color: C.dim, height: 1.2)),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}
