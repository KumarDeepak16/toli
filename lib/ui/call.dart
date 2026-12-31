import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../net/bell.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'kit.dart';
import 'theme.dart';

const _ring = 176.0, _face = 172.0;

/// Someone wants to play, where it cannot be missed. Null when it is swiped away or taken back.
/// [onOpen] gets the sheet, so that the end of the call can close it.
Future<bool?> showCall(BuildContext context, Player from, void Function(Route<Object?>) onOpen) => sheet<bool>(context, (c) {
  onOpen(ModalRoute.of(c)!);
  return Semantics(
    liveRegion: true,
    child: Column(
      children: [
        // The ring around the face runs out together with the patience of the caller.
        SizedBox.square(
          dimension: _ring,
          child: TweenAnimationBuilder(
            tween: Tween(begin: 1.0, end: 0.0),
            duration: callLasts,
            builder: (_, left, face) => Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                CircularProgressIndicator(value: left, strokeWidth: 7, strokeCap: StrokeCap.round, color: C.green, backgroundColor: C.mist),
                // The circle behind a face sits a little below the middle of its picture.
                Positioned(left: (_ring - _face) / 2, top: _ring / 2 - _face * .56, child: face!),
              ],
            ),
            child: Buddy(from.look, size: _face, mood: Mood.happy),
          ),
        ),
        const SizedBox(height: 12),
        FittedBox(child: Text(from.name, style: T.display(32))),
        const SizedBox(height: 2),
        Text(
          from.no == null ? 'wants to play with you, from the Adda' : 'wants you in the room',
          textAlign: TextAlign.center,
          style: T.body(17, color: C.dim),
        ),
        const SizedBox(height: 18),
        Row(
          spacing: 10,
          children: [
            Expanded(
              flex: 2,
              child: Pill('No', color: C.mist, onTap: () => Navigator.pop(c, false)),
            ),
            Expanded(
              flex: 3,
              child: Pill('Join', icon: SolarIconsBold.gamepad, onTap: () => Navigator.pop(c, true)),
            ),
          ],
        ),
      ],
    ),
  );
});
