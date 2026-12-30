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
  store.use(key);
}

/// The sounds float over the game, which goes on underneath.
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

/// Opens a little over half the screen. Its top is pulled up for more, or down to put it away.
/// One page for each mood, and one for what was sent lately.
class _BoardState extends State<_Board> {
  static const _half = .55, _least = .35;
  static const _moods = [Color(0xFFB9EDCF), Color(0xFFFFB8D2), Color(0xFFBFD6FF)];

  /// The page it was left on.
  static int? _left;

  late List<String> _recent = store.recent;
  late int _tab = _left ?? (_recent.isEmpty && store.pins.isEmpty ? 1 : 0);
  late final _pages = PageController(initialPage: _tab);

  /// How much of the room above the dock it takes.
  double _up = _half;
  bool _held = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _drop(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (_up < _least + .06 || v > 500 && _up <= _half) {
      soundsOpen.value = false;
      return;
    }
    setState(() {
      _held = false;
      _up = v < -500 || v <= 500 && _up > (1 + _half) / 2 ? 1 : _half;
    });
  }

  void _send(String key) {
    sendSound(widget.room, key);
    // The page being tapped keeps its order, so nothing moves under the finger.
    if (_tab != 0) setState(() => _recent = store.recent);
  }

  void _pin(String key) {
    Buzz.solid();
    setState(() => store.pin(key));
  }

  @override
  Widget build(BuildContext context) {
    final [win, lose, fun] = Sound.groups.values.toList();
    final moods = [
      win,
      lose,
      {for (final s in store.sounds) '${SoundPost.mine}${s.id}': s.name, ...fun},
    ];
    final names = {for (final m in moods) ...m}, pins = store.pins;
    final pages = [
      // Kept sounds come first. One that is gone from this phone is left out.
      {
        for (final k in [...pins, ..._recent]) k: ?names[k],
      },
      ...moods,
    ];
    return LayoutBuilder(
      builder: (context, box) => AnimatedContainer(
        duration: _held || Calm.on.value ? Duration.zero : Ease.base,
        curve: Ease.out,
        constraints: const BoxConstraints(maxWidth: 440),
        height: box.maxHeight * _up,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xF7F4F6FC),
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [BoxShadow(color: Color(0x332A2550), blurRadius: 22, offset: Offset(0, 8))],
        ),
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (d) => setState(() {
                _held = true;
                _up = (_up - d.delta.dy / box.maxHeight).clamp(_least, 1);
              }),
              onVerticalDragEnd: _drop,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Dot(SolarIconsBold.microphone, 'Record your own', size: 40, bg: bare, fg: C.coral, onTap: () => showMySounds(context)),
                        Expanded(
                          child: Tap(
                            label: _up > _half ? 'Smaller' : 'Bigger',
                            onTap: () => setState(() => _up = _up > _half ? _half : 1),
                            child: Container(
                              height: 40,
                              color: bare,
                              alignment: Alignment.center,
                              child: Container(
                                width: 38,
                                height: 5,
                                decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(3)),
                              ),
                            ),
                          ),
                        ),
                        Dot(SolarIconsOutline.altArrowDown, 'Hide the sounds', size: 40, bg: bare, onTap: () => soundsOpen.value = false),
                      ],
                    ),
                    Choice(
                      const ['Recent', 'Winning', 'Losing', 'Fun'],
                      _tab,
                      (i) => Calm.on.value ? _pages.jumpToPage(i) : _pages.animateToPage(i, duration: Ease.base, curve: Ease.out),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _left = _tab = i),
                children: [
                  for (final clips in pages)
                    clips.isEmpty
                        ? Center(
                            child: Text('Sounds you send wait here', style: T.body(15, color: C.dim)),
                          )
                        : SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 7,
                              runSpacing: 8,
                              children: [
                                for (final e in clips.entries) _chip(e, _moods[moods.indexWhere((m) => m.containsKey(e.key))], kept: pins.contains(e.key)),
                              ],
                            ),
                          ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(MapEntry<String, String> clip, Color color, {required bool kept}) => Tap(
    sound: null,
    label: '${clip.value}. Hold to ${kept ? 'put back' : 'keep in front'}',
    onTap: () => _send(clip.key),
    onLong: () => _pin(clip.key),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(color: kept ? C.sun : color, borderRadius: BorderRadius.circular(20)),
      child: Text(clip.value, style: T.body(14.5, weight: 680, height: 1.1)),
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
