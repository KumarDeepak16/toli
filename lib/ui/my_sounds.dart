import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/store.dart';
import '../core/wav.dart';
import '../net/code.dart';
import 'kit.dart';
import 'mic.dart';
import 'theme.dart';

/// Record short sounds of your own. They stay on this phone until you send one.
Future<void> showMySounds(BuildContext context) => sheet<void>(context, (_) => const _MySounds());

class _MySounds extends StatefulWidget {
  const _MySounds();
  @override
  State<_MySounds> createState() => _MySoundsState();
}

class _MySoundsState extends State<_MySounds> {
  final _name = TextEditingController();

  /// Recorded, but not saved yet.
  String? _id;

  @override
  void dispose() {
    _forget();
    _name.dispose();
    super.dispose();
  }

  void _forget() {
    if (_id case final id?) {
      final f = store.soundFile(id);
      if (f.existsSync()) f.deleteSync();
    }
    _id = null;
  }

  void _take(Wav w) {
    final id = randomId();
    store.soundFile(id)
      ..createSync(recursive: true)
      ..writeAsBytesSync(w.bytes);
    _name.text = 'Sound ${store.sounds.length + 1}';
    setState(() => _id = id);
    _play(id);
  }

  void _play(String id) => unawaited(Sound.play1(store.soundFile(id).path, 4));

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return toast('Give it a name', icon: SolarIconsOutline.dangerCircle);
    FocusScope.of(context).unfocus();
    store.addSound(_id!, name);
    Sound.play('pop');
    setState(() => _id = null);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Your own sounds', style: T.display(28)),
      Text('Saved on this phone. Friends hear one only when you send it.', style: T.body(16, color: C.dim)),
      const SizedBox(height: 20),
      if (_id case final id?) ...[
        Row(
          children: [
            Dot(SolarIconsBold.play, 'Play it', bg: C.mist, onTap: () => _play(id)),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _name,
                maxLength: 16,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                style: T.body(18, weight: 620),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Name',
                  filled: true,
                  fillColor: C.mist,
                  isDense: true,
                  contentPadding: const EdgeInsets.fromLTRB(18, 14, 18, 13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Pill('Again', icon: SolarIconsBold.restart, color: C.paper, onTap: () => setState(_forget)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Pill('Save', icon: SolarIconsBold.checkCircle, onTap: _save),
            ),
          ],
        ),
      ] else if (store.sounds.length < Store.maxSounds)
        Center(
          child: MicButton(longest: const Duration(seconds: 3), onTake: _take, idle: 'Tap and speak, up to 3 seconds'),
        )
      else
        Text('That is all ${Store.maxSounds}. Delete one to record another.', textAlign: TextAlign.center, style: T.body(16, weight: 600)),
      const SizedBox(height: 16),
      for (final s in store.sounds)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Dot(SolarIconsBold.play, 'Play ${s.name}', size: 44, bg: C.mist, onTap: () => _play(s.id)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(17, weight: 640)),
              ),
              Dot(
                SolarIconsOutline.trashBinTrash,
                'Delete ${s.name}',
                size: 44,
                bg: bare,
                onTap: () async {
                  if (!await confirm(context, 'Delete ${s.name}?', 'It is gone from this phone for good.', 'Delete') || !mounted) return;
                  setState(() => store.dropSound(s.id));
                },
              ),
            ],
          ),
        ),
    ],
  );
}
