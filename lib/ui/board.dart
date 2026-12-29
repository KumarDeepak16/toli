import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/post.dart';
import '../net/room.dart';
import 'kit.dart';
import 'my_sounds.dart';
import 'theme.dart';

DateTime _last = DateTime(0);

/// Plays a sound here and on every phone in the room.
void sendSound(Room room, String key) {
  final now = DateTime.now();
  if (now.difference(_last) < const Duration(milliseconds: 1200)) return;
  _last = now;
  SoundPost.send(room, key);
}

/// The sounds float over the game, small enough to go on playing.
final soundsOpen = ValueNotifier(false);

class SoundPanel extends StatelessWidget {
  const SoundPanel(this.room, {super.key});
  final Room room;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: soundsOpen,
    builder: (_, open, _) => IgnorePointer(
      ignoring: !open,
      child: AnimatedOpacity(
        duration: Ease.fast,
        opacity: open ? 1 : 0,
        child: AnimatedScale(
          duration: Ease.base,
          curve: open ? Ease.pop : Ease.out,
          scale: open ? 1 : .92,
          alignment: Alignment.bottomCenter,
          child: open ? _Board(room) : const SizedBox(),
        ),
      ),
    ),
  );
}

class _Board extends StatefulWidget {
  const _Board(this.room);
  final Room room;
  @override
  State<_Board> createState() => _BoardState();
}

/// Three rows of sounds that drift past each other, one for each mood. A finger holds them still.
class _BoardState extends State<_Board> with SingleTickerProviderStateMixin {
  static const _row = 30.0, _gap = 5.0;

  /// Pixels a second. The middle row runs the other way.
  static const _pace = [34.0, 42.0, 30.0];
  static const _moods = [Color(0xFFB9EDCF), Color(0xFFFFB8D2), Color(0xFFBFD6FF)];

  // Far from the start, so a finger can drag either way.
  final _at = [for (var i = 0; i < 3; i++) ScrollController(initialScrollOffset: 6000)];
  late final Ticker _drift = createTicker(_tick);
  Duration _last = Duration.zero;
  int _fingers = 0;

  @override
  void initState() {
    super.initState();
    if (!Calm.on.value) _drift.start();
  }

  @override
  void dispose() {
    _drift.dispose();
    for (final c in _at) {
      c.dispose();
    }
    super.dispose();
  }

  void _tick(Duration t) {
    final secs = min(.1, (t - _last).inMicroseconds / 1e6);
    _last = t;
    if (_fingers > 0) return;
    for (final (i, c) in _at.indexed) {
      // A row that was flung comes to rest first.
      if (c.hasClients && !c.position.isScrollingNotifier.value) c.jumpTo(c.offset + _pace[i] * secs);
    }
  }

  void _pin(String key) {
    Buzz.solid();
    setState(() => store.pin(key));
  }

  @override
  Widget build(BuildContext context) {
    final own = {for (final s in store.sounds) '${SoundPost.mine}${s.id}': s.name};
    final [win, lose, fun] = Sound.groups.values.toList();
    final names = {...own, ...win, ...lose, ...fun};
    // Kept sounds lead the first row and leave their own, so nothing is on the board twice.
    final kept = {for (final k in store.pins) k: ?names[k]};
    List<MapEntry<String, String>> rest(Map<String, String> m) => [
      for (final e in m.entries)
        if (!kept.containsKey(e.key)) e,
    ];
    final rows = [
      [...kept.entries, ...rest(win)],
      rest(lose),
      [...rest(own), ...rest(fun)],
    ];
    return Container(
      constraints: const BoxConstraints(maxWidth: 440),
      height: _row * 3 + _gap * 2 + 16,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xEBF4F6FC),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [BoxShadow(color: Color(0x332A2550), blurRadius: 22, offset: Offset(0, 8))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Stack(
              children: [
                Listener(
                  onPointerDown: (_) => _fingers++,
                  onPointerUp: (_) => _fingers = max(0, _fingers - 1),
                  onPointerCancel: (_) => _fingers = max(0, _fingers - 1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      spacing: _gap,
                      children: [
                        for (final (i, clips) in rows.indexed)
                          SizedBox(
                            height: _row,
                            child: clips.isEmpty
                                ? null
                                : ListView.builder(
                                    controller: _at[i],
                                    scrollDirection: Axis.horizontal,
                                    reverse: i == 1,
                                    itemBuilder: (_, n) => _chip(clips[n % clips.length], i, kept: kept.containsKey(clips[n % clips.length].key)),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
                // The sounds fade out before the buttons.
                const Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: 22,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0x00F4F6FC), Color(0xFFF4F6FC)])),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Dot(SolarIconsBold.microphone, 'Record your own', size: 38, bg: bare, fg: C.coral, onTap: () => showMySounds(context)),
              Dot(SolarIconsOutline.altArrowDown, 'Hide the sounds', size: 38, bg: bare, onTap: () => soundsOpen.value = false),
            ],
          ),
          const SizedBox(width: 5),
        ],
      ),
    );
  }

  Widget _chip(MapEntry<String, String> clip, int row, {required bool kept}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 3),
    child: Tap(
      sound: null,
      label: '${clip.value}. Hold to ${kept ? 'put back' : 'keep in front'}',
      onTap: () => sendSound(widget.room, clip.key),
      onLong: () => _pin(clip.key),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: kept ? C.sun : _moods[row], borderRadius: BorderRadius.circular(_row / 2)),
        child: Text(clip.value, style: T.body(13.5, weight: 680, height: 1.1)),
      ),
    ),
  );
}

/// The button for it, inside a [Group].
class SoundDot extends StatelessWidget {
  const SoundDot(this.room, {super.key, this.size = 46});
  final Room room;
  final double size;
  @override
  Widget build(BuildContext context) => Dot(SolarIconsBold.musicNote, 'Send a sound', size: size, bg: bare, onTap: () => soundsOpen.value = !soundsOpen.value);
}
