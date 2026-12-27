import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/update.dart';
import 'art.dart';
import 'kit.dart';
import 'theme.dart';

bool _asked = false;

/// Once per start, quietly. A version you put off is not offered again by
/// itself; Settings still has it.
Future<void> offerUpdate(BuildContext context) async {
  // A build with its own clips would lose them to the public version.
  if (_asked || Sound.extra.isNotEmpty) return;
  _asked = true;
  try {
    final u = await Update.find(appVersion);
    if (u == null) return await Update.tidy();
    if (store.flag('later ${u.version}', or: false) || !context.mounted) return;
    // Never over a game, a room or another sheet.
    if (currentRoom.value != null || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    await showUpdate(context, u);
  } catch (_) {
    // No internet, or GitHub is busy. The next start tries again.
  }
}

/// From Settings: always answers.
Future<void> checkUpdate(BuildContext context) async {
  try {
    final u = await Update.find(appVersion);
    if (!context.mounted) return;
    if (u == null) return toast('You have the latest version', icon: SolarIconsBold.checkCircle, color: C.green);
    await showUpdate(context, u);
  } catch (_) {
    toast('Could not reach GitHub. Try again in a while', icon: SolarIconsOutline.dangerCircle, color: C.coral);
  }
}

Future<void> showUpdate(BuildContext context, Update u) => sheet<void>(context, (_) => _UpdateSheet(u));

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet(this.u);
  final Update u;
  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  double? _at;
  File? _file;

  Future<void> _go() async {
    try {
      if (_file == null) {
        setState(() => _at = 0);
        var shown = 0;
        final f = await widget.u.fetch((v) {
          final p = (v * 100).floor();
          if (p == shown || !mounted) return;
          shown = p;
          setState(() => _at = v);
        });
        if (!mounted) return;
        setState(() {
          _file = f;
          _at = null;
        });
      }
      if (!await Update.install(_file!)) toast('Allow Toli to install apps, then tap Install again', icon: SolarIconsOutline.infoCircle);
    } catch (_) {
      if (mounted) setState(() => _at = null);
      toast('The download stopped. Try again', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u, at = _at;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: Prop('logo', size: 120)),
        const SizedBox(height: 8),
        Text('Toli ${u.version} is here', textAlign: TextAlign.center, style: T.display(28)),
        const SizedBox(height: 10),
        for (final n in u.notes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2, right: 10),
                  child: Icon(SolarIconsBold.checkCircle, size: 18, color: C.green),
                ),
                Expanded(child: Text(n, style: T.body(16, height: 1.3))),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Pill(
          at != null ? (at < 1 ? 'Downloading ${(at * 100).floor()}%' : 'Checking the file') : (_file == null ? 'Update now' : 'Install'),
          busy: at != null,
          onTap: _go,
        ),
        const SizedBox(height: 10),
        Pill(
          'Later',
          color: C.paper,
          onTap: () {
            store.setFlag('later ${u.version}', true);
            Navigator.pop(context);
          },
        ),
      ],
    );
  }
}
