import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../net/code.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'invite.dart';
import 'kit.dart';
import 'settings.dart';
import 'theme.dart';

/// Colour, title and one line about the connection.
(Color, String, String) _state(Room room, Net net) => switch (net) {
  Net.live =>
    room.isHost
        ? (C.green, 'Server on', 'It runs in this phone. Keep Toli open')
        : (C.green, 'Connected', '${room.player((room as GuestRoom).hostId)?.name ?? 'The host'} runs the room'),
  Net.opening || Net.joining => (C.sun, 'Connecting', 'This takes a few seconds'),
  Net.reconnecting => (C.sun, 'Reconnecting', 'Your seat is safe'),
  Net.off => (C.slate, 'Server off', 'Only this phone. Turn it on to let friends in'),
  Net.lost || Net.closed => (C.coral, 'Not connected', 'The room is out of reach'),
};

/// The connection as one icon with a small light. A tap tells the rest.
class NetDot extends StatelessWidget {
  const NetDot(this.room, {super.key, this.size = 40});
  final Room room;
  final double size;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: room.net,
    builder: (context, net, _) {
      final (color, title, _) = _state(room, net);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Dot(
            color == C.coral ? SolarIconsBold.linkBroken : SolarIconsBold.homeWiFiAngle,
            '$title. Who is here',
            size: size,
            onTap: () => showPeople(context, room),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: Ease.base,
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: C.paper, width: 2),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// A cross that takes somebody out of the room. Asks first when it is a person.
class KickDot extends StatelessWidget {
  const KickDot(this.room, this.p, {super.key});
  final HostRoom room;
  final Player p;

  @override
  Widget build(BuildContext context) => Tap(
    label: 'Remove ${p.name}',
    onTap: () async {
      final yes = p.isBot || await confirm(context, 'Remove ${p.name}?', 'They are out at once and cannot come back while this room is open.', 'Remove');
      if (yes) room.kick(p.id);
    },
    child: Padding(
      padding: const EdgeInsets.all(7),
      child: const DecoratedBox(
        decoration: BoxDecoration(color: C.paper, shape: BoxShape.circle),
        child: Icon(SolarIconsBold.closeCircle, size: 25, color: C.ink),
      ),
    ),
  );
}

/// The connection in words, and everyone in the room.
Future<void> showPeople(BuildContext context, Room room) => sheet<void>(
  context,
  (c) => ListenableBuilder(
    listenable: Listenable.merge([room.net, room.players]),
    builder: (_, _) {
      final (color, title, text) = _state(room, room.net.value);
      final host = room.isHost ? room.me.id : (room as GuestRoom).hostId;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SettingRow(icon: SolarIconsBold.homeWiFiAngle, color: color, title: title, text: text, end: const SizedBox()),
          const SizedBox(height: 10),
          for (final p in room.players.value)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                children: [
                  Buddy(p.look, size: 44, alive: false, mood: p.online ? Mood.idle : Mood.sleep),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.id == room.me.id ? '${p.name} (you)' : p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body(16.5, weight: 640, height: 1.2),
                        ),
                        Text(
                          p.isBot
                              ? 'CPU'
                              : p.id == host
                              ? 'Host'
                              : 'Friend',
                          style: T.body(14, color: C.dim, height: 1.2),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(color: p.online ? C.green : C.slate, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 7),
                  Text(p.online ? 'Here' : 'Away', style: T.body(14.5, weight: 600, color: C.dim)),
                  if (room.isHost && p.id != room.me.id) KickDot(room as HostRoom, p),
                ],
              ),
            ),
          if (room.net.value == Net.live) ...[
            const SizedBox(height: 14),
            Pill(
              'Invite, code ${prettyCode(room.code)}',
              icon: SolarIconsBold.userPlus,
              onTap: () {
                Navigator.pop(c);
                showInvite(context, room);
              },
            ),
          ],
        ],
      );
    },
  ),
);
