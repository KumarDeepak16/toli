import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../games/game.dart';
import '../net/code.dart';
import '../net/room.dart';
import 'art.dart';
import 'buddy.dart';
import 'chat.dart';
import 'fx.dart';
import 'game_screen.dart';
import 'home.dart';
import 'kit.dart';
import 'settings.dart';
import 'setup.dart';
import 'theme.dart';

/// Holds a room for as long as it is on screen: lobby, game, or the door
/// closing. Leaving it leaves the room.
class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key, this.solo = false});
  final bool solo;
  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  final Room room = currentRoom.value!;
  late final Fx _fx = Fx(room);
  StreamSubscription<Notice>? _sub;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    Device.awake(true);
    _fx.start();
    _sub = room.notices.listen(_onNotice);
  }

  void _onNotice(Notice n) {
    switch (n.kind) {
      case 'error':
        Sound.play('error', .6);
        Buzz.bad();
        toast(n.text, icon: SolarIconsBold.dangerCircle, color: C.mirch);
      case 'join':
        Sound.play('join');
        toast(n.text, icon: SolarIconsBold.checkCircle, color: C.tota);
      case 'leave':
        Sound.play('leave');
        toast(n.text, icon: SolarIconsBold.logout);
      case 'chat':
        final m = room.chat.items.where((m) => m.id == n.text).firstOrNull;
        final p = m == null ? null : room.player(m.from);
        if (m == null || p == null) return;
        final line = '${p.name}: ${preview(m)}';
        if (!Device.inFront) return Device.notify(p.name, preview(m));
        if (chatOpen) return;
        Sound.play('receive', .6);
        toast(line, icon: SolarIconsBold.chatRoundLine, color: C.looks[p.look[1] % 8], onTap: () => openChat(context, room));
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _fx.stop();
    Device.awake(false);
    super.dispose();
  }

  Future<void> _leave() async {
    if (_leaving) return;
    final m = room.match.value;
    final playing = m != null && m.phase != Phase.matchEnd && m.seats.contains(room.me.id);
    final guests = room.players.value.where((p) => p.id != room.me.id && !p.isBot).length;
    if (playing || (room.isHost && guests > 0)) {
      final yes = await confirm(
        context,
        room.isHost && guests > 0 ? 'Close the room?' : 'Leave the game?',
        room.isHost && guests > 0 ? 'Your phone is the server. Everyone else drops out too.' : 'This match will not count.',
        room.isHost && guests > 0 ? 'Close it' : 'Leave',
      );
      if (!yes || !mounted) return;
    }
    _leaving = true;
    if (room is GuestRoom) store.saveRoom(null, null);
    Navigator.pop(context);
    await exitRoom();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (did, _) => did ? null : _leave(),
    child: ListenableBuilder(
      listenable: Listenable.merge([room.net, room.match]),
      builder: (context, _) {
        final net = room.net.value, m = room.match.value;
        final Widget child;
        if (net == Net.joining || net == Net.lost || net == Net.closed) {
          child = _Door(room as GuestRoom, key: const ValueKey('door'), onLeave: _leave);
        } else if (m != null) {
          child = GameScreen(room, key: const ValueKey('game'), solo: widget.solo, onLeave: _leave);
        } else {
          child = _Lobby(room, key: const ValueKey('lobby'), onLeave: _leave);
        }
        return Stack(
          children: [
            AnimatedSwitcher(duration: const Duration(milliseconds: 260), switchInCurve: Ease.out, switchOutCurve: Ease.out, child: child),
            if (net == Net.reconnecting) const _Reconnecting(),
          ],
        );
      },
    ),
  );
}

class _Reconnecting extends StatelessWidget {
  const _Reconnecting();
  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: MediaQuery.paddingOf(context).bottom + 18,
    child: Center(
      child: Rise(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 20, 12),
          decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(26)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2.4, color: C.genda)),
              const SizedBox(width: 12),
              Text('Reconnecting. Your seat is safe', style: T.body(16, color: C.paper, weight: 600)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Shown while joining, and when the room is gone.
class _Door extends StatelessWidget {
  const _Door(this.room, {super.key, required this.onLeave});
  final GuestRoom room;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final net = room.net.value, joining = net == Net.joining;
    return Scaffold(
      backgroundColor: joining ? C.tint(C.aasman, .7) : C.tint(C.mirch, .8),
      body: SafeArea(
        child: Fit(
          child: Column(
            children: [
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Dot(SolarIconsOutline.altArrowLeft, 'Leave', bg: C.paper, onTap: onLeave),
              ),
              const Spacer(),
              if (joining)
                Ticking(builder: (_, t) => Buddy(room.me.look, size: 190, gaze: Offset((t * 1.4 % 2 - 1).abs() * 2 - 1, 0)))
              else
                Buddy(room.me.look, size: 190, mood: Mood.sad),
              const SizedBox(height: 28),
              Text(joining ? 'Knocking' : (net == Net.closed ? 'Room closed' : 'Nobody answered'), style: T.display(38), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                joining ? 'Looking for ${prettyCode(room.code)} on this Wi-Fi, then over the internet.' : '${room.ended}.',
                textAlign: TextAlign.center,
                style: T.body(18, color: C.deep(joining ? C.aasman : C.mirch, .7)),
              ),
              const Spacer(),
              if (net == Net.lost) ...[Pill('Try again', icon: SolarIconsBold.restart, onTap: room.again), const SizedBox(height: 10)],
              if (!joining) Pill('Back home', color: C.paper, onTap: onLeave),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _Lobby extends StatelessWidget {
  const _Lobby(this.room, {super.key, required this.onLeave});
  final Room room;
  final VoidCallback onLeave;

  Future<void> _start(BuildContext context, GameInfo g) async {
    final host = room as HostRoom;
    if (host.players.value.where((p) => p.online).length < 2) host.addBot(rivals[1].name, rivals[1].look, 1);
    final s = await sheet<Setup>(context, (_) => SetupSheet(g, players: room.players.value, me: room.me.id));
    if (s == null) return;
    final err = host.start(g.kind, s.bestOf, s.opts, s.seats);
    if (err != null) toast(err, icon: SolarIconsBold.dangerCircle, color: C.mirch);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Fit(
        pad: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Dot(SolarIconsOutline.altArrowLeft, 'Leave room', onTap: onLeave),
                  const Spacer(),
                  ChatDot(room),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.only(bottom: 28 + MediaQuery.paddingOf(context).bottom),
                children: [
                  _Ticket(room),
                  const SizedBox(height: 12),
                  _Gang(room),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 26, 6, 12),
                    child: Text(room.isHost ? 'Pick a game' : 'The host picks a game', style: T.display(22)),
                  ),
                  for (final (i, g) in games.indexed)
                    Rise(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Tap(
                          onTap: room.isHost
                              ? () => _start(context, g)
                              : () => toast('Only the host can start. Nudge them in chat', icon: SolarIconsBold.chatRoundLine),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 10, 18, 10),
                            decoration: BoxDecoration(color: C.tint(C.game(g.kind), .76), borderRadius: BorderRadius.circular(26)),
                            child: Row(
                              children: [
                                GameArt(g.kind, size: 58),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(g.name, style: T.body(19, weight: 750)),
                                      Text(
                                        g.max == 2 ? 'Two play, others watch' : 'Up to ${g.max} players',
                                        style: T.body(15, color: C.deep(C.game(g.kind), .72)),
                                      ),
                                    ],
                                  ),
                                ),
                                if (room.isHost) const Icon(SolarIconsBold.play, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The room code, ways to send it, and the server switch.
class _Ticket extends StatelessWidget {
  const _Ticket(this.room);
  final Room room;

  void _share() => SharePlus.instance.share(
    ShareParams(text: '${room.me.name} opened a room on Toli. Tap to join:\n${inviteLink(room.code)}\n\nOr type the code ${prettyCode(room.code)}'),
  );

  void _qr(BuildContext context) => sheet<void>(
    context,
    (c) => Column(
      children: [
        Text('Point a camera here', style: T.display(28)),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: C.tint(C.genda, .7), borderRadius: BorderRadius.circular(34)),
          child: QrImageView(
            data: inviteLink(room.code),
            size: 240,
            padding: EdgeInsets.zero,
            errorCorrectionLevel: QrErrorCorrectLevel.M,
            eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: C.ink),
            dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: C.ink),
          ),
        ),
        const SizedBox(height: 18),
        Text(prettyCode(room.code), style: T.display(30)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: room.net,
    builder: (context, net, _) {
      final live = net == Net.live || net == Net.reconnecting, opening = net == Net.opening;
      return AnimatedContainer(
        duration: Ease.slow,
        curve: Ease.out,
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        decoration: BoxDecoration(color: live || opening ? C.genda : C.mist, borderRadius: BorderRadius.circular(34)),
        child: Column(
          children: [
            Row(
              children: [
                AnimatedContainer(
                  duration: Ease.base,
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: live
                        ? const Color(0xFF12803F)
                        : opening
                        ? C.paper
                        : C.dim,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    live
                        ? (room.isHost ? 'Server on, in this phone' : 'You are in')
                        : opening
                        ? 'Opening the room'
                        : 'Server off',
                    style: T.body(17, weight: 700),
                  ),
                ),
                if (room case final HostRoom h)
                  Toggle(live || opening, label: 'Room server', (on) async {
                    if (on) {
                      if (!await h.open()) toast('No Wi-Fi or internet found', icon: SolarIconsBold.dangerCircle, color: C.mirch);
                    } else if (h.players.value.where((p) => !p.isBot).length < 2 ||
                        await confirm(context, 'Turn the server off?', 'Everyone who joined drops out.', 'Turn it off')) {
                      await h.shut('The host closed the room');
                    }
                  }),
              ],
            ),
            const SizedBox(height: 14),
            Semantics(
              label: live ? 'Room code ${room.code.split('').join(' ')}' : null,
              excludeSemantics: true,
              child: FittedBox(
                child: AnimatedSwitcher(
                  duration: Ease.slow,
                  switchInCurve: Ease.out,
                  child: Text(
                    live ? prettyCode(room.code) : '···· ····',
                    key: ValueKey('$live${room.code}'),
                    style: T.display(58, color: live ? C.ink : const Color(0x55000000)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (live)
              Row(
                children: [
                  Expanded(
                    child: Pill('Invite', icon: SolarIconsBold.plain2, onTap: _share),
                  ),
                  const SizedBox(width: 10),
                  Dot(SolarIconsBold.qrCode, 'Show QR code', bg: C.paper, size: 60, onTap: () => _qr(context)),
                  const SizedBox(width: 8),
                  Dot(SolarIconsBold.copy, 'Copy invite', bg: C.paper, size: 60, onTap: () => copyText(inviteLink(room.code), 'Invite copied')),
                ],
              )
            else
              SizedBox(
                height: 60,
                child: Center(
                  child: Text(opening ? 'Making a fresh code' : 'Turn it on to let friends in.', style: T.body(17, color: C.deep(C.genda, .6))),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Who is here. The host can add a CPU or remove someone.
class _Gang extends StatelessWidget {
  const _Gang(this.room);
  final Room room;

  void _add(BuildContext context) => sheet<void>(
    context,
    (c) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Add a CPU', style: T.display(28)),
        const SizedBox(height: 14),
        for (final (i, r) in rivals.indexed)
          Tap(
            onTap: () {
              Navigator.pop(c);
              final err = (room as HostRoom).addBot(r.name, r.look, i);
              err == null ? Sound.play('join') : toast(err, color: C.mirch);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Buddy(r.look, size: 62),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.name, style: T.body(19, weight: 750)),
                        Text(r.line, style: T.body(16, color: C.dim)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  Future<void> _remove(BuildContext context, Player p) async {
    if (p.isBot || await confirm(context, 'Remove ${p.name}?', 'They cannot come back to this room.', 'Remove')) (room as HostRoom).kick(p.id);
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
    decoration: BoxDecoration(color: C.mist, borderRadius: BorderRadius.circular(34)),
    child: ValueListenableBuilder(
      valueListenable: room.players,
      builder: (context, players, _) => LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / (box.maxWidth > 460 ? 6 : 4);
          return AnimatedSize(
            duration: Ease.base,
            curve: Ease.out,
            alignment: Alignment.topCenter,
            child: Wrap(
              runSpacing: 14,
              children: [
                for (final p in players)
                  SizedBox(
                    key: ValueKey(p.id),
                    width: w,
                    child: Rise(
                      child: Tap(
                        sound: null,
                        onTap: room.isHost && p.id != room.me.id ? () => _remove(context, p) : null,
                        label: '${p.name}${p.online ? '' : ', reconnecting'}',
                        child: Column(
                          children: [
                            AnimatedOpacity(
                              opacity: p.online ? 1 : .35,
                              duration: Ease.base,
                              child: Buddy(p.look, size: 62, mood: p.online ? Mood.idle : Mood.sleep),
                            ),
                            const SizedBox(height: 6),
                            Text(p.id == room.me.id ? 'You' : p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(15, weight: 700)),
                            Text(
                              p.isBot
                                  ? 'CPU'
                                  : !p.online
                                  ? 'Back soon'
                                  : p.id == (room.isHost ? room.me.id : (room as GuestRoom).hostId)
                                  ? 'Host'
                                  : 'Friend',
                              style: T.body(13, color: C.dim),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (room.isHost && players.length < maxPlayers)
                  SizedBox(
                    width: w,
                    child: Tap(
                      onTap: () => _add(context),
                      label: 'Add a CPU player',
                      child: Column(
                        children: [
                          Container(
                            margin: const EdgeInsets.all(4),
                            width: 54,
                            height: 54,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: C.paper),
                            child: const Icon(SolarIconsOutline.cpu, size: 24),
                          ),
                          const SizedBox(height: 6),
                          Text('Add CPU', style: T.body(15, weight: 700)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
