import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/post.dart';
import '../core/songs.dart';
import '../games/game.dart';
import '../net/broker.dart';
import '../net/code.dart';
import '../net/files.dart';
import '../net/room.dart';
import '../net/talk.dart';
import 'board.dart';
import 'buddy.dart';
import 'chat.dart';
import 'fx.dart';
import 'game_grid.dart';
import 'game_screen.dart';
import 'home.dart';
import 'invite.dart';
import 'kit.dart';
import 'people.dart';
import 'more.dart';
import 'player_card.dart';
import 'online.dart';
import 'rooms.dart';
import 'setup.dart';
import 'tube.dart';
import 'theme.dart';
import 'update.dart';
import 'voice.dart';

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
  late final Talk _talk = Talk(room)..addListener(_onTalk);
  late final _life = AppLifecycleListener(onHide: _talk.quiet, onShow: _back);
  String? _asked;
  StreamSubscription<Notice>? _sub;
  late final _post = SoundPost(
    room,
    onHeard: (p, name) => toast(name, title: p.name, look: p.look),
  );
  late final _songs = Songs(room);
  bool _leaving = false;

  /// Back in front after the line was given up: it is tried again without a tap.
  void _back() {
    if (room case final GuestRoom r when r.net.value == Net.lost) r.again();
  }

  @override
  void initState() {
    super.initState();
    Device.awake(true);
    _fx.start();
    _life;
    _sub = room.notices.listen(_onNotice);
    _post;
    _songs;
    room.net.addListener(_toChat);
    soundsOpen.addListener(_oneAtATime);
    _playing = room.match.value?.id;
    room.match.addListener(_onMatch);
    _toChat();
  }

  /// The sounds and the call share one place.
  void _oneAtATime() => soundsOpen.value ? _talk.open.value = false : null;

  String? _playing;

  /// A new game needs the whole screen: the panels fold, the call goes on.
  void _onMatch() {
    final id = room.match.value?.id;
    if (id == _playing) return;
    _playing = id;
    if (id != null) _talk.open.value = soundsOpen.value = false;
  }

  bool _chatShown = false;

  /// A room made for talking opens on the chat, once. The lobby waits behind it.
  void _toChat() {
    if (_chatShown || !room.chatFirst || !room.isHost && room.net.value != Net.live) return;
    _chatShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? openChat(context, room) : null);
  }

  void _onTalk() {
    if (_talk.joined || _talk.busy) Device.call<void>('songtalk');
    if (_talk.asking == _asked) return;
    _asked = _talk.asking;
    if (_asked != null) Sound.play('receive');
    askToHear(room, _talk);
  }

  void _onNotice(Notice n) {
    switch (n.kind) {
      case 'error':
        Sound.play('error', .6);
        Buzz.bad();
        toast(n.text, icon: SolarIconsOutline.dangerCircle, color: C.coral);
      case 'join':
        // The host is often still in the chat app where the link went out.
        if (!Device.inFront) return Device.notify(n.text, 'Tap to play');
        Sound.play('join');
        toast(n.text, icon: SolarIconsBold.checkCircle, color: C.green);
      case 'leave':
        Sound.play('leave');
        toast(n.text, icon: SolarIconsOutline.logout);
      case 'chat':
        final m = room.chat.items.where((m) => m.id == n.text).firstOrNull;
        final p = m == null ? null : room.player(m.from);
        if (m == null || p == null) return;
        // Songs come in by themselves, a whole list at once.
        if (m.file?.mime == songMime) return room.chat.seen();
        if (!Device.inFront) return Device.notify(p.name, preview(m), facePicture(p.look));
        if (chatOpen) return;
        Sound.play('receive', .6);
        // Stickers show themselves, big, instead of a line of text.
        if (m.kind == 'sticker') return;
        toast(preview(m), title: p.name, look: p.look, onTap: () => openChat(context, room));
    }
  }

  @override
  void dispose() {
    room.net.removeListener(_toChat);
    _sub?.cancel();
    _post.close();
    _songs.close();
    _fx.stop();
    _life.dispose();
    _talk
      ..removeListener(_onTalk)
      ..dispose();
    soundsOpen.removeListener(_oneAtATime);
    room.match.removeListener(_onMatch);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      soundsOpen.value = false;
      ringing.value = const {};
      toastKey.currentState?.drop(_talk.answer);
    });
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
    onPopInvokedWithResult: (did, _) {
      if (did) return;
      if (tubeWide.value) {
        tubeWide.value = false;
      } else {
        soundsOpen.value ? soundsOpen.value = false : _leave();
      }
    },
    child: ListenableBuilder(
      listenable: Listenable.merge([room.net, room.match]),
      builder: (context, _) {
        final net = room.net.value, m = room.match.value;
        final Widget child;
        if (net == Net.joining || net == Net.lost || net == Net.closed) {
          child = _Door(room as GuestRoom, key: const ValueKey('door'), onLeave: _leave);
        } else if (m != null) {
          child = GameScreen(room, _talk, key: const ValueKey('game'), solo: widget.solo, onLeave: _leave);
        } else {
          child = _Lobby(room, _talk, key: const ValueKey('lobby'), onLeave: _leave);
        }
        return Stack(
          children: [
            AnimatedSwitcher(duration: const Duration(milliseconds: 260), switchInCurve: Ease.out, switchOutCurve: Ease.out, child: child),
            if (net == Net.reconnecting) _Reconnecting(room),
            Positioned.fill(child: StickerPop(room)),
            // Above the dock, or under the header where the buttons sit there.
            Positioned(
              left: 14,
              right: 14,
              top: MediaQuery.paddingOf(context).top + 8,
              bottom: MediaQuery.paddingOf(context).bottom + 20 + (m == null || Dock.fits(context) ? Dock.height : 0),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Stack(alignment: Alignment.bottomCenter, children: [VoicePanel(room, _talk), SoundPanel(room)]),
              ),
            ),
            // Last, because nothing may lie over it.
            Positioned.fill(child: TubePlayer(_songs)),
          ],
        );
      },
    ),
  );
}

class _Reconnecting extends StatelessWidget {
  const _Reconnecting(this.room);
  final Room room;
  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    top: MediaQuery.paddingOf(context).top + 4,
    child: Center(
      child: Rise(
        child: Tap(
          label: 'Reconnecting. Your seat is safe',
          onTap: () => showPeople(context, room),
          child: Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(13),
            decoration: const BoxDecoration(color: C.ink, shape: BoxShape.circle),
            child: const CircularProgressIndicator(strokeWidth: 2.6, color: C.sun),
          ),
        ),
      ),
    ),
  );
}

/// What the door says while it knocks: true things, and what would help.
class _Knocking extends StatefulWidget {
  const _Knocking(this.code);
  final String code;
  @override
  State<_Knocking> createState() => _KnockingState();
}

class _KnockingState extends State<_Knocking> {
  final _since = Stopwatch()..start();
  late final _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _t;
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _since.elapsed.inSeconds;
    final (title, text) = s < 9
        ? ('Knocking', 'Looking for ${prettyCode(widget.code)} on this Wi-Fi and over the internet.')
        : !Broker.online
        ? ('No internet here', 'Turn on Wi-Fi or mobile data. We go on by ourselves.')
        : ('Nobody at the door yet', 'You are online. Ask your friend to open Toli. You get in the moment they do.');
    return Semantics(
      liveRegion: true,
      child: AnimatedSwitcher(
        duration: Ease.base,
        child: Column(
          key: ValueKey(title),
          children: [
            Text(title, style: T.display(32), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: T.body(16)),
          ],
        ),
      ),
    );
  }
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
      body: Backdrop(
        joining ? lookColor(room.me.look) : C.coral,
        strong: true,
        child: SafeArea(
          child: Fit(
            child: Column(
              children: [
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Dot(SolarIconsOutline.altArrowLeft, 'Leave', onTap: onLeave),
                ),
                const Spacer(),
                if (joining)
                  Ticking(builder: (_, t) => Buddy(room.me.look, size: 230, disc: false, gaze: Offset((t * 1.4 % 2 - 1).abs() * 2 - 1, 0)))
                else
                  Buddy(room.me.look, size: 230, disc: false, mood: Mood.sad),
                const SizedBox(height: 28),
                if (joining)
                  _Knocking(room.code)
                else ...[
                  Text(
                    net == Net.lost
                        ? 'Nobody answered'
                        : switch (room.out) {
                            Out.closed => 'Room closed',
                            Out.denied => 'Could not join',
                            Out.oldMe => 'Time to update',
                            Out.oldHost => 'The host needs an update',
                          },
                    style: T.display(32),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text('${room.ended}.', textAlign: TextAlign.center, style: T.body(16)),
                ],
                const Spacer(),
                if (net == Net.closed && room.out == Out.oldMe) ...[
                  Pill('Update Toli', icon: SolarIconsBold.downloadMinimalistic, onTap: () => checkUpdate(context)),
                  const SizedBox(height: 10),
                ],
                if (net == Net.closed && room.out == Out.oldHost) ...[
                  Pill('Send them the new app', icon: SolarIconsBold.share, onTap: shareApp),
                  const SizedBox(height: 10),
                ],
                if (net == Net.lost || net == Net.closed && room.out == Out.oldHost) ...[
                  Pill('Try again', icon: SolarIconsBold.restart, color: net == Net.lost ? C.sun : C.paper, onTap: room.again),
                  const SizedBox(height: 10),
                ],
                if (!joining) Pill('Back home', color: C.paper, onTap: onLeave),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Who is being rung, and how that goes.
class _Calling extends StatelessWidget {
  const _Calling();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ringing,
    builder: (_, calls, _) => AnimatedSize(
      duration: Ease.base,
      curve: Ease.out,
      alignment: Alignment.topCenter,
      child: Column(
        children: [
          const SizedBox(width: double.infinity),
          for (final MapEntry(key: no, value: call) in calls.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Glass(
                radius: 28,
                pad: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: Row(
                  children: [
                    Buddy(call.who.look, size: 52, mood: call.on ? Mood.idle : Mood.sad),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(call.who.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(17, weight: 680, height: 1.2)),
                            Text(call.text, style: T.body(14.5, color: C.dim, height: 1.2)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (call.on)
                      const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3, color: C.ink))
                    else
                      Dot(SolarIconsOutline.closeCircle, 'Close', size: 40, bg: bare, onTap: () => stopRinging(no)),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Lobby extends StatelessWidget {
  const _Lobby(this.room, this.talk, {super.key, required this.onLeave});
  final Room room;
  final Talk talk;
  final VoidCallback onLeave;

  Future<void> _start(BuildContext context, GameInfo g) async {
    final host = room as HostRoom;
    if (!g.solo && host.players.value.where((p) => p.online).length < 2) host.addBot(rivals[1].name, rivals[1].look, 1);
    final s = await sheet<Setup>(
      context,
      (_) => SetupSheet(
        g,
        players: room.players.value,
        me: room.me.id,
        onCpu: () {
          // The next one who is not here yet, so three CPUs are three characters.
          final i = host.players.value.where((p) => p.isBot).length % rivals.length;
          return host.addBot(rivals[i].name, rivals[i].look, i) == null ? host.players.value.last : null;
        },
      ),
    );
    if (s == null) return;
    final err = host.start(g.kind, s.bestOf, s.opts, s.seats);
    if (err != null) toast(err, icon: SolarIconsOutline.dangerCircle, color: C.coral);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Backdrop(
      lookColor(room.me.look),
      child: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Fit(
              pad: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Dot(SolarIconsOutline.altArrowLeft, 'Leave room', onTap: onLeave),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            room.isHost ? 'Your room' : "${room.player((room as GuestRoom).hostId)?.name ?? 'The'} room",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.display(23),
                          ),
                        ),
                        Group([MoreDot(room, size: 42, onLeave: onLeave)]),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.only(bottom: 32 + Dock.height + MediaQuery.paddingOf(context).bottom),
                      children: [
                        const _Calling(),
                        _Ticket(room),
                        const SizedBox(height: 10),
                        _Gang(room, talk),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 22, 6, 10),
                          child: Text(room.isHost ? 'Pick a game' : 'The host picks a game', style: T.display(21)),
                        ),
                        GameGrid(
                          onTap: (g) =>
                              room.isHost ? _start(context, g) : toast('Only the host can start. Nudge them in chat', icon: SolarIconsBold.chatRoundLine),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 12 + MediaQuery.paddingOf(context).bottom,
            child: Center(child: Dock(room, talk)),
          ),
        ],
      ),
    ),
  );
}

/// The room code, ways to send it, and the server switch.
class _Ticket extends StatelessWidget {
  const _Ticket(this.room);
  final Room room;

  Future<void> _renew(BuildContext context, HostRoom h) async {
    if (!await confirm(context, 'Make a new code?', 'The old code and old invites stop working. Everyone inside stays.', 'New code')) return;
    await h.renew() ? toast('New code. Share it again', icon: SolarIconsBold.checkCircle, color: C.green) : toast('Turn the server on first', color: C.coral);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([room.net, room.codes]),
    builder: (context, _) {
      final net = room.net.value;
      final live = net == Net.live || net == Net.reconnecting, opening = net == Net.opening;
      return Glass(
        radius: 32,
        glow: live || opening ? C.sun : null,
        pad: const EdgeInsets.fromLTRB(18, 13, 14, 14),
        child: Column(
          children: [
            Row(
              children: [
                NetDot(room, size: 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    label: live ? 'Room code ${room.code.split('').join(' ')}' : null,
                    excludeSemantics: true,
                    child: AnimatedSwitcher(
                      duration: Ease.slow,
                      switchInCurve: Ease.out,
                      child: FittedBox(
                        key: ValueKey('$live${room.code}'),
                        child: Text(live ? prettyCode(room.code) : '···· ····', style: T.display(46, color: live ? C.ink : const Color(0x44000000))),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                if (room case final HostRoom h)
                  Toggle(live || opening, label: 'Room server', (on) async {
                    if (on) {
                      if (!await openServer(h)) toast('No Wi-Fi or internet found', icon: SolarIconsOutline.dangerCircle, color: C.coral);
                    } else if (alone(h) || await confirm(context, 'Turn the server off?', 'Everyone who joined drops out.', 'Turn it off')) {
                      await h.shut('The host closed the room');
                    }
                  })
                else
                  const SizedBox(width: 44),
              ],
            ),
            const SizedBox(height: 10),
            if (live)
              Row(
                children: [
                  Expanded(
                    child: Pill('Invite', icon: SolarIconsBold.plain2, onTap: () => showInvite(context, room)),
                  ),
                  const SizedBox(width: 8),
                  if (room case final HostRoom h) ...[
                    Dot(SolarIconsOutline.refresh, 'Make a new code', size: 54, bg: C.paper, onTap: () => _renew(context, h)),
                    const SizedBox(width: 8),
                  ],
                  Tap(
                    onTap: () => shareWhatsApp(room),
                    label: 'Share on WhatsApp',
                    child: Container(
                      width: 54,
                      height: 54,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF25D366)),
                      child: Image.asset('assets/brand/whatsapp.png', width: 27),
                    ),
                  ),
                ],
              )
            else
              SizedBox(
                height: 54,
                child: Center(
                  child: Text(opening ? 'Opening your room' : 'Turn it on to let friends in.', style: T.body(15, color: C.dim)),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Who is here. The host can add a CPU, ping a friend, or remove someone.
class _Gang extends StatelessWidget {
  const _Gang(this.room, this.talk);
  final Room room;
  final Talk talk;

  void _add(BuildContext context) => sheet<void>(
    context,
    (c) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Add a CPU player', style: T.display(25)),
        const SizedBox(height: 14),
        for (final (i, r) in rivals.indexed)
          Tap(
            onTap: () {
              Navigator.pop(c);
              final err = (room as HostRoom).addBot(r.name, r.look, i);
              err == null ? Sound.play('join') : toast(err, color: C.coral);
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

  @override
  Widget build(BuildContext context) => Glass(
    radius: 32,
    pad: const EdgeInsets.fromLTRB(8, 14, 8, 12),
    child: ListenableBuilder(
      listenable: Listenable.merge([room.players, room.net]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final players = room.players.value;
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
                      child: Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          Tap(
                            sound: null,
                            onTap: () => showPlayer(context, p.id == room.me.id ? room.me : p),
                            label: '${p.name}${p.online ? '' : ', reconnecting'}',
                            child: Column(
                              children: [
                                AnimatedOpacity(
                                  opacity: p.online ? 1 : .35,
                                  duration: Ease.base,
                                  child: Buddy(p.look, size: 66, mood: p.online ? Mood.idle : Mood.sleep),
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
                          if (room.isHost && p.id != room.me.id) Transform.translate(offset: const Offset(27, 0), child: KickDot(room as HostRoom, p)),
                        ],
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
                if (room.isHost && room.net.value == Net.live && players.length < maxPlayers)
                  SizedBox(
                    width: w,
                    child: Tap(
                      onTap: () async {
                        if (await showGang(context, room: room) case (call: final p?)) unawaited(callFriend(room, p));
                      },
                      label: 'Ping a friend',
                      child: Column(
                        children: [
                          Container(
                            margin: const EdgeInsets.all(4),
                            width: 54,
                            height: 54,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: C.paper),
                            child: const Icon(SolarIconsOutline.bell, size: 24),
                          ),
                          const SizedBox(height: 6),
                          Text('Ping', style: T.body(15, weight: 700)),
                        ],
                      ),
                    ),
                  ),
                if (room.isHost && room.net.value == Net.live && players.length < maxPlayers)
                  SizedBox(
                    width: w,
                    child: Tap(
                      onTap: () async {
                        await showOnline(context, room);
                      },
                      label: 'Ask someone from the Adda',
                      child: Column(
                        children: [
                          Container(
                            margin: const EdgeInsets.all(4),
                            width: 54,
                            height: 54,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: C.paper),
                            child: const Icon(SolarIconsOutline.usersGroupRounded, size: 24),
                          ),
                          const SizedBox(height: 6),
                          Text('Adda', style: T.body(15, weight: 700)),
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
