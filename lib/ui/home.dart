import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/level.dart';
import '../games/game.dart';
import 'game_screen.dart';
import 'art.dart';
import 'buddy.dart';
import 'join.dart';
import 'kit.dart';
import 'profile.dart';
import 'room_screen.dart';
import 'settings.dart';
import 'setup.dart';
import 'stats.dart';
import 'theme.dart';

/// CPU players, from kind to ruthless.
const rivals = [
  (name: 'Golu Glitch', look: [1, 1, 3, 3, 0], line: 'Easy. Runs on low battery.'),
  (name: 'Pinky Pixel', look: [6, 2, 0, 1, 8], line: 'Medium. Smiles, then beats you.'),
  (name: 'Chacha Chip', look: [7, 7, 0, 2, 7], line: 'Hard. Has seen every move since 1974.'),
];

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;

  void refresh() => mounted ? setState(() {}) : null;

  Future<void> _go(Widget w) async {
    await Navigator.push(context, screen<void>(w));
    refresh();
  }

  Future<void> _host({bool chat = false}) async {
    Device.call<void>('ask');
    final room = enter(newHost())..chatFirst = chat;
    room.open().then((ok) {
      if (!ok && currentRoom.value == room) toast('No Wi-Fi or internet found. You can still play the CPU', icon: SolarIconsBold.dangerCircle, color: C.coral);
    });
    await _go(const RoomScreen());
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
                        onChat: () => _host(chat: true),
                        onJoin: () => showJoin(context).then((_) => refresh()),
                        onSolo: _solo,
                        onStats: () => setState(() => _tab = 1),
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
  const _Play({required this.onHost, required this.onChat, required this.onJoin, required this.onSolo, required this.onStats, required this.onMe});
  final VoidCallback onHost, onChat, onJoin, onStats, onMe;
  final void Function(GameInfo) onSolo;

  @override
  Widget build(BuildContext context) {
    final me = store.profile!, last = store.lastRoom;
    final back = last != null && DateTime.now().difference(last.at) < const Duration(minutes: 15);
    final s = Stats.of(store.history, me.id);
    final party = games.where((g) => g.max > 2).toList(), duel = games.where((g) => g.max == 2).toList();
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
                    Text('Hey ${me.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.display(27)),
                    Text('Who are we beating today?', style: T.body(16, color: C.dim)),
                  ],
                ),
              ),
              Tap(label: 'Change your player', onTap: onMe, child: Buddy(me.look, size: 64)),
            ],
          ),
          const SizedBox(height: 14),
          Rise(
            child: _Hero(onHost: onHost, onChat: onChat, onJoin: onJoin),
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
          const SizedBox(height: 10),
          Rise(
            index: 1,
            child: Tap(
              onTap: onStats,
              label: 'Stats. ${s.played} played, ${s.won} won, streak ${s.streak}',
              child: Glass(
                radius: 24,
                pad: const EdgeInsets.fromLTRB(16, 13, 16, 15),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text('Level ${Level.of(store.score)}', style: T.display(21)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            Level.title(Level.of(store.score)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.body(15, color: C.dim),
                          ),
                        ),
                        Text('${s.won} won', style: T.body(15, weight: 650)),
                        if (s.streak > 1) ...[
                          const SizedBox(width: 10),
                          const Icon(SolarIconsBold.fire, size: 18, color: C.coral),
                          Text(' ${s.streak}', style: T.body(15, weight: 650)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 9),
                    LevelBar(store.score),
                  ],
                ),
              ),
            ),
          ),
          _title('Party games', 'Up to 8 players, or you and the CPU'),
          LayoutBuilder(
            builder: (_, b) {
              final n = b.maxWidth > 520 ? 4 : 2, w = (b.maxWidth - (n - 1) * 10) / n;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, g) in party.indexed)
                    Rise(
                      index: i + 2,
                      child: SizedBox(
                        width: w,
                        child: _Tile(g, onTap: () => onSolo(g)),
                      ),
                    ),
                ],
              );
            },
          ),
          _title('Head to head', 'Two players, winner takes it'),
          for (final g in duel) Rise(index: 6, child: _Tile(g, wide: true, onTap: () => onSolo(g))),
        ],
      ),
    );
  }

  Widget _title(String a, String b) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 24, 4, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(a, style: T.display(22)),
        Text(b, style: T.body(15, color: C.dim)),
      ],
    ),
  );
}

/// The gang, and the ways into a room.
class _Hero extends StatelessWidget {
  const _Hero({required this.onHost, required this.onChat, required this.onJoin});
  final VoidCallback onHost, onChat, onJoin;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: const Color(0xFFFFE3A6), borderRadius: BorderRadius.circular(34)),
    child: Column(
      children: [
        const SizedBox(height: 20),
        Text('Get the gang in', style: T.display(34)),
        const SizedBox(height: 2),
        Text('Your phone is the server', style: T.body(15, weight: 560)),
        const SizedBox(height: 10),
        const _Gang(),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 13, 12, 12),
          color: const Color(0xF2FFFFFF),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: Pill('Open a room', onTap: onHost)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Pill('Join', color: C.paper, onTap: onJoin),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Pill('Just chat', icon: SolarIconsBold.chatRoundLine, color: const Color(0xFFD8CBFF), onTap: onChat),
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
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(17, weight: 700, height: 1.15)),
        const SizedBox(height: 1),
        Text(
          g.tagline,
          maxLines: wide ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: T.body(14, color: C.dim, height: 1.2),
        ),
      ],
    );
    return Tap(
      onTap: onTap,
      label: '${g.name}. ${g.tagline}',
      child: Glass(
        radius: 28,
        glow: C.game(g.kind),
        pad: const EdgeInsets.fromLTRB(16, 12, 14, 14),
        child: wide
            ? Row(
                children: [
                  Expanded(child: text),
                  GameArt(g.kind, size: 96),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: GameArt(g.kind, size: 104)),
                  const SizedBox(height: 8),
                  text,
                ],
              ),
      ),
    );
  }
}
