import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/store.dart';
import '../net/code.dart';
import 'buddy.dart';
import 'kit.dart';
import 'stats.dart';
import 'theme.dart';

/// The room of this phone, and older ones from before there was only one. Null means "a new one".
typedef RoomPick = ({SavedRoom? room});

Future<RoomPick?> showRooms(BuildContext context) => sheet<RoomPick>(context, (_) => const _Rooms());

String roomName(SavedRoom r) => r.people.isEmpty ? 'Nobody joined yet' : r.people.map((p) => p.name).join(', ');

class _Rooms extends StatefulWidget {
  const _Rooms();
  @override
  State<_Rooms> createState() => _RoomsState();
}

class _RoomsState extends State<_Rooms> {
  Future<void> _drop(SavedRoom r) async {
    if (!await confirm(context, 'Delete this room?', 'Its code stops working and its chat is gone from this phone.', 'Delete')) return;
    store.dropRoom(r);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final all = store.rooms;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Your room', style: T.display(28)),
        const SizedBox(height: 2),
        Text(all.isEmpty ? 'Start it and share the code.' : 'Always the same code and chat. You can change the code inside.', style: T.body(16, color: C.dim)),
        const SizedBox(height: 14),
        Pill(
          all.isEmpty ? 'Start your room' : 'Open your room',
          icon: SolarIconsBold.chatRoundLine,
          onTap: () => Navigator.pop<RoomPick>(context, (room: all.firstOrNull)),
        ),
        const SizedBox(height: 12),
        for (final r in all)
          Tap(
            onTap: () => Navigator.pop<RoomPick>(context, (room: r)),
            label: 'Open the room with ${roomName(r)}',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Buddy(r.people.firstOrNull?.look ?? store.profile!.look, size: 48, alive: false),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(roomName(r), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(17, weight: 660)),
                        Text(
                          '${r.last.isEmpty ? prettyCode(r.code) : r.last}, ${ago(r.at).toLowerCase()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(14.5, color: C.dim),
                        ),
                      ],
                    ),
                  ),
                  Dot(SolarIconsOutline.trashBinMinimalistic, 'Delete this room', size: 42, onTap: () => _drop(r)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
