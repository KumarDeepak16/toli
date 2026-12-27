import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' show basenameWithoutExtension;
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import 'about.dart';
import 'buddy.dart';
import 'kit.dart';
import 'profile.dart';
import 'theme.dart';
import 'update.dart';

class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key, required this.onChanged});
  final VoidCallback onChanged;
  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  bool _checking = false;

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
    return Fit(
      pad: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView(
        padding: EdgeInsets.only(top: 14, bottom: 100 + MediaQuery.paddingOf(context).bottom),
        children: [
          Text('Settings', style: T.display(27)),
          const SizedBox(height: 14),
          Tap(
            onTap: () async {
              await Navigator.push(context, screen<void>(const ProfileEdit()));
              setState(() {});
              widget.onChanged();
            },
            child: Glass(
              radius: 32,
              glow: lookColor(me.look),
              pad: const EdgeInsets.fromLTRB(20, 0, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(me.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.display(27)),
                        Text('Change player or name', style: T.body(15, color: C.dim)),
                      ],
                    ),
                  ),
                  Buddy(me.look, size: 128, disc: false),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Glass(
            radius: 30,
            pad: const EdgeInsets.fromLTRB(14, 6, 16, 6),
            child: Column(
              children: [
                _switch(SolarIconsBold.volumeLoud, C.blue, 'sound', 'Sounds', 'Taps, wins and warnings'),
                _switch(SolarIconsBold.soundwave, C.pink, 'voice', 'Voices', 'Oh no, shabash and the rest', after: () => Sound.say('shabash')),
                _switch(SolarIconsBold.hashtagSquare, C.violet, 'numbers', 'Bingo numbers', 'Read out loud as they are called'),
                _switch(SolarIconsBold.smartphoneVibration, C.coral, 'haptics', 'Vibration', 'A small buzz on moves'),
                _switch(SolarIconsBold.batteryHalf, C.green, 'calm', 'Less motion', 'Turns on by itself in battery saver', or: false, after: Calm.refresh),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Tap(
            onTap: () async {
              await sheet<void>(context, (_) => const _Sounds());
              if (mounted) setState(() {});
            },
            child: Glass(
              radius: 30,
              pad: const EdgeInsets.fromLTRB(14, 6, 18, 6),
              child: SettingRow(
                icon: SolarIconsBold.musicNote,
                color: C.violet,
                title: 'My sounds',
                text: store.sounds.isEmpty ? 'Add your own for wins and losses' : '${store.sounds.length} added',
                end: const Icon(SolarIconsOutline.altArrowRight, size: 20),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Tap(
            onTap: _checking
                ? null
                : () async {
                    setState(() => _checking = true);
                    await checkUpdate(context);
                    if (mounted) setState(() => _checking = false);
                  },
            child: Glass(
              radius: 30,
              pad: const EdgeInsets.fromLTRB(14, 6, 18, 6),
              child: SettingRow(
                icon: SolarIconsBold.downloadMinimalistic,
                color: C.sky,
                title: 'Check for updates',
                text: 'You have $appVersion',
                end: _checking
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.6, color: C.ink))
                    : const Icon(SolarIconsOutline.altArrowRight, size: 20),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Tap(
            onTap: () => Navigator.push(context, screen<void>(const AboutScreen())),
            child: const Glass(
              radius: 30,
              pad: EdgeInsets.fromLTRB(14, 6, 18, 6),
              child: SettingRow(
                icon: SolarIconsBold.heart,
                color: C.violet,
                title: 'About Toli',
                text: 'Version $appVersion, made by Deepak Kumar',
                end: Icon(SolarIconsOutline.altArrowRight, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Title bar shared by pushed screens.
/// Sounds from this phone that play now and then after a round.
class _Sounds extends StatefulWidget {
  const _Sounds();
  @override
  State<_Sounds> createState() => _SoundsState();
}

class _SoundsState extends State<_Sounds> {
  Future<void> _add() async {
    try {
      for (final f in await FilePicker.pickFiles(type: FileType.audio)) {
        if (f.path == null) continue;
        final err = store.addSound(File(f.path!), f.name);
        if (err != null) toast(err, title: f.name, icon: SolarIconsOutline.dangerCircle, color: C.coral);
      }
    } on PlatformException {
      toast('That file could not be opened', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Sound.hush();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('My sounds', style: T.display(28)),
      const SizedBox(height: 2),
      Text('They play now and then after a round, on this phone only. Friends do not hear them.', style: T.body(16, color: C.dim)),
      const SizedBox(height: 10),
      for (final f in store.sounds)
        Row(
          children: [
            Dot(SolarIconsBold.play, 'Play', size: 42, bg: C.mist, onTap: () => Sound.play1(f.path)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(basenameWithoutExtension(f.path), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(17, weight: 620)),
            ),
            Dot(
              SolarIconsOutline.trashBinMinimalistic,
              'Remove',
              size: 48,
              onTap: () {
                Sound.hush();
                f.deleteSync();
                setState(() {});
              },
            ),
          ],
        ),
      const SizedBox(height: 14),
      Pill('Add a sound', icon: SolarIconsBold.addCircle, onTap: _add),
    ],
  );
}

class Bar extends StatelessWidget {
  const Bar(this.title, {super.key, this.action, this.under});
  final String title;
  final Widget? action, under;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
    child: Row(
      children: [
        Dot(SolarIconsOutline.altArrowLeft, 'Back', onTap: () => Navigator.pop(context)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: T.display(23)),
              ?under,
            ],
          ),
        ),
        ?action,
      ],
    ),
  );
}

/// An Apple-style settings row: coloured icon tile, title, one line, a control.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, this.icon, this.color = C.ink, this.tile, required this.title, required this.text, required this.end});
  final IconData? icon;
  final Color color;

  /// Replaces the plain icon, for brand marks.
  final Widget? tile;
  final String title, text;
  final Widget end;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
    child: Row(
      children: [
        tile ?? IconTile(icon!, color),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: T.body(16, weight: 650)),
              Text(text, style: T.body(14, color: C.dim, height: 1.2)),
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
  const IconTile(this.icon, this.color, {super.key});
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Tile(color, size: 42, child: Icon(icon, size: 23, color: C.paper));
}

/// App-icon shaped tile.
class Tile extends StatelessWidget {
  const Tile(this.color, {super.key, required this.child, this.size = 60});
  final Color color;
  final Widget child;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: ShapeDecoration(
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(size * .34),
        side: const BorderSide(color: Color(0x40FFFFFF), width: 1),
      ),
      color: color,
    ),
    child: child,
  );
}

void copyText(String s, String said) {
  Clipboard.setData(ClipboardData(text: s));
  toast(said, icon: SolarIconsBold.checkCircle);
}
