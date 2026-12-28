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

Future<void> showBoard(BuildContext context, Room room) => sheet<void>(context, (_) => _Board(room, context));

class _Board extends StatefulWidget {
  const _Board(this.room, this.under);
  final Room room;

  /// The screen below this sheet, to open the recorder from.
  final BuildContext under;
  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  static const _tints = [Color(0xFFFFD66B), Color(0xFFFFB8D2), Color(0xFFBFD6FF), Color(0xFFB9EDCF), Color(0xFFD8CBFF)];

  void _pin(String key) {
    Buzz.solid();
    setState(() => store.pin(key));
  }

  @override
  Widget build(BuildContext context) {
    final own = {for (final s in store.sounds) '${SoundPost.mine}${s.id}': s.name};
    final all = {'Your own': own, ...Sound.groups}, names = {for (final g in all.values) ...g};
    // Kept sounds leave their group, so nothing is on the board twice.
    final kept = {for (final k in store.pins) k: ?names[k]};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Send a sound', style: T.display(28)),
        Text(kept.isEmpty ? 'Hold one to keep it on top.' : 'Hold one to keep it on top, or to put it back.', style: T.body(16, color: C.dim)),
        for (final MapEntry(key: title, value: clips) in {if (kept.isNotEmpty) 'Your picks': kept, ...all}.entries)
          if (title == 'Your picks' || title == 'Your own' || clips.keys.any((k) => !kept.containsKey(k))) ...[
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 10),
              child: Text(title, style: T.body(16, weight: 700)),
            ),
            Wrap(
              spacing: 9,
              runSpacing: 11,
              alignment: WrapAlignment.center,
              children: [
                for (final (i, e) in clips.entries.where((e) => title == 'Your picks' || !kept.containsKey(e.key)).indexed)
                  GestureDetector(
                    key: ValueKey(e.key),
                    onLongPress: () => _pin(e.key),
                    child: Pill(
                      e.value,
                      icon: title == 'Your picks' ? SolarIconsBold.star : null,
                      small: true,
                      wide: false,
                      color: title == 'Your picks' ? C.sun : _tints[i % 5],
                      onTap: () => sendSound(widget.room, e.key),
                    ),
                  ),
                if (title == 'Your own')
                  Pill(
                    'Record',
                    icon: SolarIconsBold.microphone,
                    small: true,
                    wide: false,
                    color: C.coral,
                    onTap: () {
                      Navigator.pop(context);
                      showMySounds(widget.under);
                    },
                  ),
              ],
            ),
          ],
      ],
    );
  }
}

/// The button for it, inside a [Group].
class SoundDot extends StatelessWidget {
  const SoundDot(this.room, {super.key, this.size = 46});
  final Room room;
  final double size;
  @override
  Widget build(BuildContext context) => Dot(SolarIconsBold.musicNote, 'Send a sound', size: size, bg: bare, onTap: () => showBoard(context, room));
}
