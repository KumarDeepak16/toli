import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/songs.dart';
import '../net/tube.dart';
import 'about.dart';
import 'buddy.dart';
import 'kit.dart';
import 'theme.dart';
import 'tube.dart';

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
        onTap: () => s != null && s.tube ? tubeWide.value = true : sheet<void>(context, (_) => SongList(songs)),
      ),
    );
  }
}

String _clock(int ms) => '${ms ~/ 60000}:${'${ms ~/ 1000 % 60}'.padLeft(2, '0')}';

/// The song that plays, what comes next, and ways to add more.
class SongList extends StatefulWidget {
  const SongList(this.songs, {super.key});
  final Songs songs;
  @override
  State<SongList> createState() => _SongListState();
}

class _SongListState extends State<SongList> {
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
    listenable: Listenable.merge([songs.song, songs.making, songs.room.chat, songs.news]),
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
              'It plays on every phone at the same moment, also while you play.',
              textAlign: TextAlign.center,
              style: T.body(16, color: C.dim),
            ),
          ] else ...[
            _card(s),
            if (s.next.isNotEmpty) ...[const SizedBox(height: 18), Text('Up next', style: T.display(20)), for (final t in s.next) _row(t)],
          ],
          const SizedBox(height: 18),
          Pill(
            making > 0 ? 'Getting $making ready' : 'From this phone',
            icon: making > 0 ? null : SolarIconsBold.musicNote,
            color: s == null ? C.sun : C.paper,
            busy: making > 0,
            onTap: making > 0 ? null : _pick,
          ),
          const SizedBox(height: 10),
          Pill('From YouTube', icon: SolarIconsBold.play, color: C.paper, onTap: () => _tube(context, songs)),
        ],
      );
    },
  );

  Widget _card(Song s) {
    final (:name, :by) = songs.about(s.id);
    final long = songs.length(s.track), look = (by ?? songs.room.me).look, color = lookColor(look), at = _held?.round() ?? s.now.clamp(0, long);
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(color: C.tint(color, .62), borderRadius: BorderRadius.circular(30)),
      child: Column(
        children: [
          Row(
            children: [
              // The video itself is right above.
              if (!s.tube) ...[Buddy(look, size: 84, mood: s.on ? Mood.love : Mood.idle, alive: s.on), const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.display(21)),
                    const SizedBox(height: 2),
                    if (s.tube)
                      Text('From YouTube', style: T.body(15, color: C.dim))
                    else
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
              value: at.toDouble(),
              // Not known until YouTube has it.
              max: long == 0 ? 1 : long.toDouble(),
              semanticFormatterCallback: (v) => _clock(v.round()),
              onChanged: s.wait || long == 0 ? null : (v) => setState(() => _held = v),
              onChangeEnd: (v) {
                _held = null;
                songs.seek(v.round());
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final ms in [at, long]) Text(_clock(ms), style: T.body(13.5, color: C.dim)),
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
          Tube.has(t.id) ? _Picture(t.id, 40) : Buddy((by ?? songs.room.me).look, size: 40, alive: false),
          const SizedBox(width: 12),
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(16, weight: 620)),
          ),
          const SizedBox(width: 8),
          if (songs.length(t) case final ms when ms > 0) Text(_clock(ms), style: T.body(14, color: C.dim)),
          Dot(SolarIconsOutline.closeCircle, 'Take $name off the list', size: 44, bg: bare, onTap: () => songs.remove(t.id)),
        ],
      ),
    );
  }
}

/// The picture of a video, or a note where there is none.
class _Picture extends StatelessWidget {
  const _Picture(this.id, this.size);
  final String id;
  final double size;

  @override
  Widget build(BuildContext context) {
    final note = ColoredBox(
      color: C.ink,
      child: Icon(SolarIconsBold.musicNote, size: size * .45, color: C.paper),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .28),
      child: SizedBox.square(
        dimension: size,
        child: Tube.isVideo(id) ? Image.network(Tube.picture(id), fit: BoxFit.cover, errorBuilder: (_, _, _) => note) : note,
      ),
    );
  }
}

/// Two ways from YouTube: share to Toli, or a copied link.
Future<void> _tube(BuildContext context, Songs songs) => sheet<void>(
  context,
  (c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('From YouTube', textAlign: TextAlign.center, style: T.display(28)),
      Text(
        'In YouTube, open a song or a playlist, tap Share, then Toli. It starts here for everyone.',
        textAlign: TextAlign.center,
        style: T.body(16, color: C.dim),
      ),
      const SizedBox(height: 18),
      Pill('Open YouTube', onTap: () => openLink('https://www.youtube.com')),
      const SizedBox(height: 10),
      Pill(
        'Play the copied link',
        color: C.paper,
        onTap: () async {
          final id = Tube.idIn((await Clipboard.getData('text/plain'))?.text ?? '');
          if (id == null) return toast('Copy a link in YouTube first', icon: SolarIconsOutline.infoCircle);
          if (c.mounted) Navigator.pop(c);
          songs.addTube(id);
        },
      ),
      const SizedBox(height: 12),
      Text(
        'Each phone plays it from YouTube, with its ads. It pauses here while Toli is behind another app.',
        textAlign: TextAlign.center,
        style: T.body(14, color: C.dim),
      ),
    ],
  ),
);
