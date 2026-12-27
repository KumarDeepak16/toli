import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/level.dart';
import '../core/store.dart';
import '../games/game.dart';
import 'art.dart';
import 'buddy.dart';
import 'join.dart';
import 'kit.dart';
import 'profile.dart';
import 'room_screen.dart';
import 'rooms.dart';
import 'settings.dart';
import 'setup.dart';
import 'stats.dart';
import 'theme.dart';
import 'update.dart';

/// CPU players, from kind to ruthless.
const rivals = [
  (name: 'GoluGlitch', look: [1, 1, 3, 3, 0], line: 'Easy. Runs on low battery.'),
  (name: 'PinkyPixel', look: [6, 2, 0, 1, 8], line: 'Medium. Smiles, then beats you.'),
  (name: 'ChachaChip', look: [7, 7, 0, 2, 7], line: 'Hard. Has seen every move since 1974.'),
];

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;
  late final Timer _update;

  @override
  void initState() {
    super.initState();
    // After the screen has settled.
    _update = Timer(const Duration(seconds: 2), () => mounted ? offerUpdate(context) : null);
  }

  @override
  void dispose() {
    _update.cancel();
    super.dispose();
  }

  void refresh() => mounted ? setState(() {}) : null;

  Future<void> _go(Widget w) async {
    await Navigator.push(context, screen<void>(w));
    refresh();
  }

  Future<void> _host({bool chat = false, SavedRoom? saved}) async {
    Device.call<void>('ask');
    final room = (saved == null ? enter(newHost()) : await reopen(saved))..chatFirst = chat;
    room.open().then((ok) {
      if (!ok && currentRoom.value == room) {
        toast('No Wi-Fi or internet found. You can still play the CPU', icon: SolarIconsOutline.dangerCircle, color: C.coral);
      }
    });
    if (mounted) await _go(const RoomScreen());
  }

  /// The chat button and the row on home both lead here.
  Future<void> _rooms() async {
    final pick = await showRooms(context);
    if (pick != null && mounted) return _host(chat: true, saved: pick.room);
    refresh();
  }

  Future<void> _solo(GameInfo g) async {
    final s = await sheet<Setup>(context, (_) => SetupSheet(g, solo: true));
    if (s == null || !mounted) return;
    final room = enter(newHost());
    final cpu = rivals[s.rival];
    room.addBot(cpu.name, cpu.look, s.rival);
    final err = room.start(g.kind, s.bestOf, s.opts, [for (final p in room.players.value) p.id]);
    if (err != null) {
      await exitRoom();
      return toast(err, color: C.coral);
    }
    await _go(const RoomScreen(solo: true));
  }

  @override
  Widget build(BuildContext context) {
    final me = store.profile!;
    return Scaffold(
      body: Backdrop(
        lookColor(me.look),
        child: Stack(
          children: [
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: IndexedStack(
                  index: _tab,
                  children: [
                    for (final (i, w) in [
                      _Play(
                        onHost: _host,
                        onChat: _rooms,
                        onJoin: () => showJoin(context).then((_) => refresh()),
                        onSolo: _solo,
                        onMe: () => _go(const ProfileEdit()),
                      ),
                      StatsTab(key: ValueKey('stats${store.history.length}')),
                      SettingsTab(onChanged: refresh),
                    ].indexed)
                      TickerMode(enabled: i == _tab, child: w),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 12 + MediaQuery.paddingOf(context).bottom,
              child: Center(child: _Nav(_tab, (i) => setState(() => _tab = i))),
            ),
          ],
        ),
      ),
    );
  }
}

class _Nav extends StatelessWidget {
  const _Nav(this.tab, this.onTab);
  final int tab;
  final ValueChanged<int> onTab;

  static const _items = [
    (SolarIconsBold.gamepad, SolarIconsOutline.gamepad, 'Play'),
    (SolarIconsBold.chart, SolarIconsOutline.chart, 'Stats'),
    (SolarIconsBold.settings, SolarIconsOutline.settings, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) => Glass(
    radius: 34,
    blur: true,
    pad: const EdgeInsets.all(6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, (on, off, label)) in _items.indexed)
          Semantics(
            selected: i == tab,
            child: Tap(
              onTap: () => onTab(i),
              label: label,
              child: AnimatedContainer(
                duration: Ease.base,
                curve: Ease.out,
                height: 52,
                width: i == tab ? 118 : 66,
                decoration: BoxDecoration(color: i == tab ? C.ink : const Color(0x00FFFFFF), borderRadius: BorderRadius.circular(27)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(i == tab ? on : off, size: 23, color: i == tab ? C.paper : C.ink),
                    if (i == tab)
                      Flexible(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            softWrap: false,
                            style: T.body(15, weight: 650, color: C.paper, height: 1.1),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Play extends StatelessWidget {
  const _Play({required this.onHost, required this.onChat, required this.onJoin, required this.onSolo, required this.onMe});
  final VoidCallback onHost, onChat, onJoin, onMe;
  final void Function(GameInfo) onSolo;

  @override
  Widget build(BuildContext context) {
    final me = store.profile!, last = store.lastRoom, rooms = store.rooms;
    final back = last != null && DateTime.now().difference(last.at) < const Duration(minutes: 15);
    return Fit(
      pad: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView(
        padding: EdgeInsets.only(top: 8, bottom: 100 + MediaQuery.paddingOf(context).bottom),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Hey ${me.name}', maxLines: 1, style: T.display(27)),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Who are we beating today?', maxLines: 1, style: T.body(16, color: C.dim)),
                    ),
                  ],
                ),
              ),
              Dot(SolarIconsBold.chatRoundLine, 'Chat with friends', size: 50, bg: C.paper, onTap: onChat),
              const SizedBox(width: 10),
              Tap(
                label: 'Change your player. Level ${Level.of(store.score)}, ${Level.title(Level.of(store.score))}',
                onTap: onMe,
                child: _Me(me.look, store.score),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Rise(
            child: _Hero(onHost: onHost, onJoin: onJoin),
          ),
          if (back) ...[
            const SizedBox(height: 10),
            Pill(
              'Back to your room',
              icon: SolarIconsBold.restart,
              color: C.green,
              onTap: () => joinRoom(Navigator.of(context), last.code, token: last.token),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(child: Text('Quick play', style: T.display(22))),
                Text('You and the CPU', style: T.body(15, color: C.dim)),
              ],
            ),
          ),
          // Short names in a row of three, long ones get the wide tiles.
          for (final (row, wide) in [(games.where((g) => g.name.length < 12).toList(), false), (games.where((g) => g.name.length >= 12).toList(), true)])
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                children: [
                  for (final (i, g) in row.indexed) ...[
                    if (i > 0) const SizedBox(width: 9),
                    Expanded(
                      child: Rise(
                        index: i + (wide ? 4 : 1),
                        child: _Tile(g, wide: wide, onTap: () => onSolo(g)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (rooms.isNotEmpty)
            Rise(
              index: 6,
              child: Tap(
                onTap: onChat,
                label: 'Your rooms, ${rooms.length}',
                child: Glass(
                  radius: 26,
                  pad: const EdgeInsets.fromLTRB(12, 9, 16, 9),
                  child: Row(
                    children: [
                      Buddy(rooms.first.people.firstOrNull?.look ?? me.look, size: 42, alive: false),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Your rooms', style: T.body(16, weight: 680, height: 1.2)),
                            Text(
                              roomName(rooms.first),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.body(14.5, color: C.dim, height: 1.2),
                            ),
                          ],
                        ),
                      ),
                      Text('${rooms.length}', style: T.count(20)),
                      const SizedBox(width: 6),
                      const Icon(SolarIconsOutline.altArrowRight, size: 20),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Your face, a thin ring that fills towards the next level, and the level.
class _Me extends StatelessWidget {
  const _Me(this.look, this.score);
  final List<int> look;
  final int score;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 64,
    child: Stack(
      children: [
        Positioned.fill(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: Level.progress(score)),
            duration: Calm.on.value ? Duration.zero : const Duration(milliseconds: 900),
            curve: Ease.out,
            builder: (_, v, _) =>
                CircularProgressIndicator(value: v, strokeWidth: 3.5, strokeCap: StrokeCap.round, color: C.sun, backgroundColor: const Color(0x1F15141B)),
          ),
        ),
        Center(child: Buddy(look, size: 52)),
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            constraints: const BoxConstraints(minWidth: 22),
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: C.ink,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: C.paper, width: 2),
            ),
            child: Text('${Level.of(score)}', style: T.body(11.5, weight: 760, color: C.paper, height: 1)),
          ),
        ),
      ],
    ),
  );
}

/// The gang, and the ways into a room.
class _Hero extends StatelessWidget {
  const _Hero({required this.onHost, required this.onJoin});
  final VoidCallback onHost, onJoin;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: const Color(0xFFFFE3A6), borderRadius: BorderRadius.circular(34)),
    child: Column(
      children: [
        const SizedBox(height: 16),
        Text('Get the gang in', style: T.display(31)),
        Text('Your phone is the server', style: T.body(15, weight: 560)),
        const SizedBox(height: 6),
        const _Gang(),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 13, 12, 12),
          color: C.paper,
          child: Row(
            children: [
              Expanded(child: Pill('Open a room', onTap: onHost)),
              const SizedBox(width: 10),
              Expanded(
                child: Pill('Join', color: C.paper, onTap: onJoin),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Five friends who hop in turn every few seconds. Tap to set them off.
class _Gang extends StatefulWidget {
  const _Gang();
  @override
  State<_Gang> createState() => _GangState();
}

class _GangState extends State<_Gang> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
  Timer? _next;

  @override
  void initState() {
    super.initState();
    _next = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && !Calm.on.value && TickerMode.valuesOf(context).enabled) _c.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _next?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Tap(
    sound: 'pop',
    label: 'The gang',
    onTap: () => _c.forward(from: 0),
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Gang(_c)),
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.g, {required this.onTap, this.wide = false});
  final GameInfo g;
  final VoidCallback onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: '${g.name}. ${g.tagline}',
    child: Glass(
      radius: 26,
      glow: C.game(g.kind),
      pad: wide ? const EdgeInsets.fromLTRB(14, 8, 6, 8) : const EdgeInsets.fromLTRB(6, 10, 6, 11),
      child: wide
          ? Row(
              children: [
                Expanded(child: Text(g.name, maxLines: 3, style: T.body(16, weight: 700, height: 1.15))),
                GameArt(g.kind, size: 70),
              ],
            )
          : Column(
              children: [
                GameArt(g.kind, size: 76),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(g.name, style: T.body(16, weight: 700, height: 1.15)),
                ),
              ],
            ),
    ),
  );
}
