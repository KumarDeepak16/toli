import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../net/room.dart';
import 'kit.dart';
import 'theme.dart';

DateTime _last = DateTime(0);

/// Plays a sound here and on every phone in the room.
void sendSound(Room room, String key) {
  final now = DateTime.now();
  if (now.difference(_last) < const Duration(milliseconds: 1200)) return;
  _last = now;
  Sound.send(key);
  room.signal('*', {'k': 'snd', 's': key});
}

/// A sound from a friend. [seen] keeps one person from drowning out the rest.
void hearSound(Room room, String from, Object? key, Map<String, DateTime> seen) {
  final p = room.player(from), now = DateTime.now();
  if (p == null || key is! String || !RegExp(r'^[\w-]{1,40}$').hasMatch(key)) return;
  if (now.difference(seen[from] ?? DateTime(0)) < const Duration(seconds: 1)) return;
  seen[from] = now;
  Sound.send(key);
  toast(Sound.board[key] ?? key.split('-').last.replaceAll('_', ' '), title: p.name, look: p.look);
}

Future<void> showBoard(BuildContext context, Room room) => sheet<void>(
  context,
  (_) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Send a sound', style: T.display(28)),
      Text('Everyone in the room hears it.', style: T.body(16, color: C.dim)),
      const SizedBox(height: 16),
      Wrap(
        spacing: 9,
        runSpacing: 11,
        alignment: WrapAlignment.center,
        children: [
          for (final (i, e) in Sound.board.entries.indexed)
            Pill(
              e.value,
              small: true,
              wide: false,
              color: const [Color(0xFFFFD66B), Color(0xFFFFB8D2), Color(0xFFBFD6FF), Color(0xFFB9EDCF), Color(0xFFD8CBFF)][i % 5],
              onTap: () => sendSound(room, e.key),
            ),
        ],
      ),
    ],
  ),
);

/// The button for it, inside a [Group].
class SoundDot extends StatelessWidget {
  const SoundDot(this.room, {super.key, this.size = 46});
  final Room room;
  final double size;
  @override
  Widget build(BuildContext context) => Dot(SolarIconsBold.musicNote, 'Send a sound', size: size, bg: bare, onTap: () => showBoard(context, room));
}
