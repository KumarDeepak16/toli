import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../net/code.dart';
import '../net/room.dart';
import '../net/talk.dart';
import 'board.dart';
import 'chat.dart';
import 'invite.dart';
import 'kit.dart';
import 'rules.dart';
import 'settings.dart';
import 'song.dart';
import 'theme.dart';
import 'voice.dart';

/// Live voice, sounds, songs and chat, floating at the bottom where the thumb is.
class Dock extends StatelessWidget {
  const Dock(this.room, this.talk, {super.key});
  final Room room;
  final Talk talk;

  static const height = 60.0;

  /// Short phones need the height for the board, so there it stays in the header.
  static bool fits(BuildContext context) => MediaQuery.sizeOf(context).height >= 700;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xF7FFFFFF),
      borderRadius: BorderRadius.circular(height / 2),
      boxShadow: const [BoxShadow(color: Color(0x242A2550), blurRadius: 18, offset: Offset(0, 6))],
    ),
    child: Padding(
      padding: const EdgeInsets.all(5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          MicDot(room, talk, size: 50, bg: bare),
          SoundDot(room, size: 50),
          const SongDot(size: 50),
          ChatDot(room, size: 50, bg: bare),
        ],
      ),
    ),
  );
}

/// The same three behind one floating button, for a screen that types or records at the bottom.
class FloatDock extends StatefulWidget {
  const FloatDock(this.room, this.talk, {super.key});
  final Room room;
  final Talk talk;
  @override
  State<FloatDock> createState() => _FloatDockState();
}

class _FloatDockState extends State<FloatDock> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.room.chat,
    builder: (_, _) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        AnimatedSwitcher(
          duration: Ease.fast,
          switchInCurve: Ease.out,
          transitionBuilder: (w, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(alignment: Alignment.centerRight, scale: Tween(begin: .9, end: 1.0).animate(a), child: w),
          ),
          child: _open ? Dock(widget.room, widget.talk) : const SizedBox(height: Dock.height),
        ),
        DecoratedBox(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Color(0x242A2550), blurRadius: 18, offset: Offset(0, 6))],
          ),
          child: Dot(
            _open ? SolarIconsOutline.closeCircle : SolarIconsBold.chatRound,
            _open ? 'Close' : 'Voice, sounds and chat',
            size: 50,
            bg: const Color(0xF7FFFFFF),
            badge: _open ? 0 : widget.room.chat.unread,
            onTap: () => setState(() => _open = !_open),
          ),
        ),
      ],
    ),
  );
}

/// The three dots: switches on top, then what else can be done here.
class MoreDot extends StatelessWidget {
  const MoreDot(this.room, {super.key, this.kind, this.onReload, this.onDone, required this.onLeave, this.size = 46});
  final Room room;

  /// The game on screen, for its rules.
  final String? kind;

  /// Opens the game on this phone again, for games that can.
  final VoidCallback? onReload;

  /// Ends the game for this player, with the points so far. For games without an end.
  final VoidCallback? onDone;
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
            if (kind != null) ('rules', SolarIconsOutline.questionCircle, C.blue, 'How to play', 'Three short steps'),
            if (onDone != null) ('done', SolarIconsBold.flag, C.green, 'Finish', 'Your points count'),
            if (onReload != null) ('reload', SolarIconsBold.restart, C.sun, 'Reload the game', 'If it looks stuck. You stay in and keep your points'),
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
      case 'done':
        onDone?.call();
      case 'reload':
        onReload?.call();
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
        ('voice', SolarIconsBold.musicNote, C.pink, 'Meme clips'),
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
