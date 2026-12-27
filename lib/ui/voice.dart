import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../net/room.dart';
import '../net/talk.dart';
import 'chat.dart';
import 'kit.dart';
import 'theme.dart';

/// Microphone switch. Red while you are live.
class MicDot extends StatelessWidget {
  const MicDot(this.room, this.talk, {super.key, this.size = 46, this.bg = const Color(0xB3FFFFFF)});
  final Room room;
  final Talk talk;
  final double size;
  final Color bg;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: talk,
    builder: (_, _) => Dot(
      talk.micOn ? SolarIconsBold.microphone : SolarIconsOutline.microphone,
      talk.micOn ? 'Turn your microphone off' : 'Talk live',
      size: size,
      bg: talk.micOn ? C.coral : bg,
      fg: talk.micOn ? C.paper : C.ink,
      onTap: () async {
        if (!talk.micOn && alone(room)) return needPeople(context, room);
        final was = talk.micOn, err = await talk.toggle();
        if (err != null) return toast(err, icon: SolarIconsBold.microphone, color: C.coral);
        toast(
          was ? 'Your microphone is off' : 'Friends who say yes can hear you',
          title: was ? null : 'You are live',
          icon: SolarIconsBold.microphone,
          color: was ? C.ink : C.coral,
        );
      },
    ),
  );
}

/// Asks before any voice is played.
void askToHear(Room room, Talk talk) {
  final who = talk.asking, p = who == null ? null : room.player(who);
  if (p == null) return;
  toast('is live. Want to listen?', title: p.name, look: p.look, yes: 'Listen', no: 'No', onAnswer: talk.answer);
}
