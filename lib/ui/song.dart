import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/songs.dart';
import 'buddy.dart';
import 'kit.dart';
import 'theme.dart';

/// Songs for everyone. It has a colour while one plays, and nothing else on screen changes.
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
        s == null ? 'Play songs together' : 'The song everyone hears',
        size: size,
        bg: s == null ? bare : C.sun,
        onTap: () => sheet<void>(context, (_) => _Sheet(songs)),
      ),
    );
  }
}

String _clock(int ms) => '${ms ~/ 60000}:${'${ms ~/ 1000 % 60}'.padLeft(2, '0')}';

class _Sheet extends StatefulWidget {
  const _Sheet(this.songs);
  final Songs songs;
  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  late final Songs songs = widget.songs;
  late final _tick = Timer.periodic(const Duration(milliseconds: 500), (_) => songs.song.value?.on ?? false ? setState(() {}) : null);

  /// Where the finger holds the line, before it lets go.
  double? _held;

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Future<void> _pick() async {
    final List<PlatformFile> got;
    try {
      got = await FilePicker.pickFiles(type: FileType.audio);
    } on PlatformException {
      return toast('Those songs could not be opened', icon: SolarIconsOutline.dangerCircle, color: C.coral);
    }
    final why = await songs.add([
      for (final f in got)
        if (f.path case final path?) (file: File(path), name: f.name),
    ]);
    if (why != null) toast(why, icon: SolarIconsOutline.dangerCircle, color: C.coral);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([songs.song, songs.making, songs.room.chat]),
    builder: (_, _) {
      final s = songs.song.value, making = songs.making.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s == null) ...[
            Center(child: Buddy(songs.room.me.look, size: 132, disc: false, mood: Mood.love)),
            const SizedBox(height: 6),
            Text('Listen together', textAlign: TextAlign.center, style: T.display(28)),
            Text(
              'Pick songs from this phone. They play on every phone at the same moment, also while you play.',
              textAlign: TextAlign.center,
              style: T.body(16, color: C.dim),
            ),
          ] else ...[
            _card(s),
            if (s.next.isNotEmpty) ...[const SizedBox(height: 18), Text('Up next', style: T.display(20)), for (final t in s.next) _row(t)],
          ],
          const SizedBox(height: 18),
          Pill(
            making > 0 ? 'Getting $making ready' : (s == null ? 'Pick songs' : 'Add songs'),
            icon: making > 0 ? null : SolarIconsBold.musicNote,
            color: s == null ? C.sun : C.paper,
            busy: making > 0,
            onTap: making > 0 ? null : _pick,
          ),
        ],
      );
    },
  );

  Widget _card(Song s) {
    final (:name, :by) = songs.about(s.id);
    final look = (by ?? songs.room.me).look, color = lookColor(look), at = _held?.round() ?? s.now.clamp(0, s.track.ms);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(color: C.tint(color, .62), borderRadius: BorderRadius.circular(30)),
      child: Column(
        children: [
          Row(
            children: [
              Buddy(look, size: 84, mood: s.on ? Mood.love : Mood.idle, alive: s.on),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.display(21)),
                    const SizedBox(height: 2),
                    ValueListenableBuilder(
                      valueListenable: songs.room.files.progress(s.id),
                      builder: (_, p, _) => Text(
                        p < 1
                            ? 'On its way here, ${(p.clamp(0, 1) * 100).round()}%'
                            : s.wait
                            ? 'Starts when everyone has it'
                            : by == null || by.id == songs.room.me.id
                            ? 'Picked by you'
                            : 'Picked by ${by.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body(15, color: C.dim),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SliderTheme(
            data: const SliderThemeData(
              trackHeight: 6,
              activeTrackColor: C.ink,
              inactiveTrackColor: Color(0x2215141B),
              thumbColor: C.ink,
              overlayColor: Color(0x1415141B),
              thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8),
              padding: EdgeInsets.symmetric(vertical: 12),
            ),
            child: Slider(
              value: at.toDouble().clamp(0, s.track.ms.toDouble()),
              max: s.track.ms.toDouble(),
              semanticFormatterCallback: (v) => _clock(v.round()),
              onChanged: s.wait ? null : (v) => setState(() => _held = v),
              onChangeEnd: (v) {
                _held = null;
                songs.seek(v.round());
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final ms in [at, s.track.ms]) Text(_clock(ms), style: T.body(13.5, color: C.dim)),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 18,
            children: [
              Dot(SolarIconsBold.stop, 'Stop for everyone', size: 50, onTap: songs.stop),
              Dot(
                s.on ? SolarIconsBold.pause : SolarIconsBold.play,
                s.on ? 'Pause for everyone' : 'Play for everyone',
                size: 68,
                bg: C.ink,
                fg: C.paper,
                onTap: songs.toggle,
              ),
              Opacity(
                opacity: s.next.isEmpty ? .4 : 1,
                child: Dot(SolarIconsBold.skipNext, 'Next song', size: 50, onTap: s.next.isEmpty ? null : songs.skip),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(Track t) {
    final (:name, :by) = songs.about(t.id);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Buddy((by ?? songs.room.me).look, size: 40, alive: false),
          const SizedBox(width: 12),
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(16, weight: 620)),
          ),
          const SizedBox(width: 8),
          Text(_clock(t.ms), style: T.body(14, color: C.dim)),
          Dot(SolarIconsOutline.closeCircle, 'Take $name off the list', size: 44, bg: bare, onTap: () => songs.remove(t.id)),
        ],
      ),
    );
  }
}
