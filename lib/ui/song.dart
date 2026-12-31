import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/songs.dart';
import 'kit.dart';
import 'theme.dart';

/// A song for everyone. It has a colour while one plays, and nothing else on screen changes.
class SongDot extends StatelessWidget {
  const SongDot({super.key, this.size = 46});
  final double size;

  @override
  Widget build(BuildContext context) {
    final songs = Songs.now;
    if (songs == null) return const SizedBox();
    return ValueListenableBuilder(
      valueListenable: songs.song,
      builder: (_, s, _) => Dot(
        SolarIconsBold.headphonesRound,
        s == null ? 'Play a song together' : 'The song everyone hears',
        size: size,
        bg: s == null ? bare : C.sun,
        onTap: () => sheet<void>(context, (_) => _Sheet(songs)),
      ),
    );
  }
}

class _Sheet extends StatefulWidget {
  const _Sheet(this.songs);
  final Songs songs;
  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  bool _busy = false;

  Future<void> _pick() async {
    final List<PlatformFile> got;
    try {
      got = await FilePicker.pickFiles(type: FileType.audio);
    } on PlatformException {
      return toast('That song could not be opened', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
    if (got.isEmpty || got.first.path == null || !mounted) return;
    setState(() => _busy = true);
    final why = await widget.songs.start(File(got.first.path!), got.first.name);
    if (why != null) toast(why, icon: SolarIconsOutline.dangerCircle, color: C.coral);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.songs.song, widget.songs.room.chat]),
    builder: (_, _) {
      final songs = widget.songs, s = songs.song.value, name = songs.meta?.name;
      final pick = Pill(s == null ? 'Pick a song' : 'Pick another', color: s == null ? C.sun : C.paper, busy: _busy, onTap: _busy ? null : _pick);
      if (s == null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Listen together', style: T.display(28)),
            Text(
              _busy
                  ? 'Getting it ready for everyone. A long song can take half a minute.'
                  : 'Pick a song from this phone. It plays on every phone at the same moment, also while you play.',
              style: T.body(16, color: C.dim),
            ),
            const SizedBox(height: 18),
            pick,
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name == null ? 'A song' : name.replaceFirst(RegExp(r'\.m4a$'), ''), maxLines: 2, overflow: TextOverflow.ellipsis, style: T.display(24)),
          ValueListenableBuilder(
            valueListenable: songs.room.files.progress(s.id),
            builder: (_, p, _) => Text(
              p < 1
                  ? 'On its way to this phone, ${(p.clamp(0, 1) * 100).round()}%'
                  : s.wait
                  ? 'Starts when everyone has it'
                  : s.on
                  ? 'Plays for everyone'
                  : 'Paused for everyone',
              style: T.body(16, color: C.dim),
            ),
          ),
          const SizedBox(height: 18),
          Pill(s.on ? 'Pause' : (s.wait ? 'Start now' : 'Play'), icon: s.on ? SolarIconsBold.pause : SolarIconsBold.play, onTap: songs.toggle),
          const SizedBox(height: 10),
          pick,
          const SizedBox(height: 10),
          Pill('Stop the song', color: C.paper, onTap: songs.stop),
        ],
      );
    },
  );
}
