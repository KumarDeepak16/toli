import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../games/game.dart';
import 'art.dart';
import 'buddy.dart';
import 'history.dart';
import 'join.dart';
import 'kit.dart';
import 'profile.dart';
import 'room_screen.dart';
import 'settings.dart';
import 'setup.dart';
import 'theme.dart';

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Future<void> _go(Widget w) async {
    await Navigator.push(context, screen<void>(w));
    if (mounted) setState(() {});
  }

  Future<void> _host() async {
    Device.call<void>('ask');
    final room = enter(newHost());
    room.open().then((ok) {
      if (!ok && currentRoom.value == room)
        toast('No Wi-Fi or internet found. You can still play with the CPU', icon: SolarIconsBold.dangerCircle, color: C.mirch);
    });
    await _go(const RoomScreen());
  }

  Future<void> _solo(GameInfo g) async {
    final s = await sheet<Setup>(context, (_) => SetupSheet(g, solo: true));
    if (s == null || !mounted) return;
    final room = enter(newHost(), shared: false);
    final cpu = rivals[s.rival];
    room.addBot(cpu.name, cpu.look, s.rival);
    final err = room.start(g.kind, s.bestOf, s.opts, [for (final p in room.players.value) p.id]);
    if (err != null) {
      await exitRoom();
      return toast(err, color: C.mirch);
    }
    await _go(const RoomScreen(solo: true));
  }

  @override
  Widget build(BuildContext context) {
    final me = store.profile!;
    final last = store.lastRoom;
    final back = last != null && DateTime.now().difference(last.at) < const Duration(minutes: 15);
    final wide = MediaQuery.sizeOf(context).width > 640;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Fit(
          pad: const EdgeInsets.symmetric(horizontal: 18),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 20),
                  child: Row(
                    children: [
                      Tap(
                        label: 'Edit your character',
                        onTap: () => _go(const ProfileEdit()),
                        child: Container(
                          decoration: BoxDecoration(color: C.tint(C.looks[me.look[1] % 8]), shape: BoxShape.circle),
                          padding: const EdgeInsets.all(5),
                          child: Buddy(me.look, size: 46),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(me.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.display(24)),
                      ),
                      Dot(SolarIconsOutline.history, 'Past games', onTap: () => _go(const HistoryScreen())),
                      const SizedBox(width: 8),
                      Dot(SolarIconsOutline.settings, 'Settings', onTap: () => _go(const SettingsScreen())),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Rise(
                  child: _RoomCard(onHost: _host, onJoin: () => showJoin(context).then((_) => mounted ? setState(() {}) : null)),
                ),
              ),
              if (back)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Pill(
                      'Back to your room',
                      icon: SolarIconsBold.restart,
                      color: C.tota,
                      onTap: () => joinRoom(Navigator.of(context), last.code, token: last.token),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 30, 4, 14),
                  child: Text('Play the CPU', style: T.display(22)),
                ),
              ),
              SliverToBoxAdapter(
                child: Rise(index: 1, child: _GameCard(games[0], wide: true, onTap: () => _solo(games[0]))),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 12)),
              SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: wide ? 4 : 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 124 + MediaQuery.textScalerOf(context).scale(78),
                ),
                delegate: SliverChildListDelegate.fixed([
                  for (final (i, g) in games.skip(1).indexed)
                    Rise(
                      index: i + 2,
                      child: _GameCard(g, onTap: () => _solo(g)),
                    ),
                ]),
              ),
              SliverToBoxAdapter(child: SizedBox(height: 28 + MediaQuery.paddingOf(context).bottom)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The main thing to do here: get the gang together.
class _RoomCard extends StatelessWidget {
  const _RoomCard({required this.onHost, required this.onJoin});
  final VoidCallback onHost, onJoin;

  static const _gang = [
    [2, 1, 0, 1, 3, 1],
    [4, 6, 1, 0, 0, 0],
    [1, 3, 0, 4, 4, 3],
    [0, 4, 0, 1, 5, 2],
  ];

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(34),
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(C.genda, C.paper, .28)!, C.genda]),
    ),
    child: Column(
      children: [
        const SizedBox(height: 26),
        Text('Get the gang in', style: T.display(34)),
        const SizedBox(height: 6),
        Text('Your phone is the server.', style: T.body(17, weight: 550)),
        const SizedBox(height: 14),
        SizedBox(
          height: 104,
          child: LayoutBuilder(
            builder: (_, b) {
              final w = min(b.maxWidth / 4.1, 88.0);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final (i, l) in _gang.indexed)
                    Positioned(
                      left: b.maxWidth / 2 - w * 2.12 + i * w * 1.06 - w * .04,
                      top: i.isEven ? 6 : 18,
                      child: Buddy(l, size: w * 1.16),
                    ),
                ],
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.all(14),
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

class _GameCard extends StatelessWidget {
  const _GameCard(this.g, {required this.onTap, this.wide = false});
  final GameInfo g;
  final VoidCallback onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final c = C.game(g.kind);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(g.name, style: T.display(wide ? 28 : 19, height: 1.02)),
        const SizedBox(height: 4),
        Text(g.tagline, style: T.body(15, color: C.deep(c, .72), height: 1.15)),
      ],
    );
    return Tap(
      onTap: onTap,
      label: '${g.name}. ${g.tagline}',
      child: Container(
        height: wide ? 138 : null,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: C.tint(c, .74), borderRadius: BorderRadius.circular(30)),
        child: wide
            ? Row(
                children: [
                  Expanded(child: text),
                  GameArt(g.kind, size: 104),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.topRight,
                      child: FittedBox(child: GameArt(g.kind, size: 88)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  text,
                ],
              ),
      ),
    );
  }
}

/// Three CPU characters, from kind to ruthless.
const rivals = [
  (name: 'Bablu', look: [3, 6, 2, 3, 2, 4], line: 'Easy. Mostly here for snacks.'),
  (name: 'Pinky', look: [2, 1, 0, 2, 3, 5], line: 'Medium. Keeps you honest.'),
  (name: 'Chacha', look: [1, 3, 0, 0, 4, 3], line: 'Hard. Has played since 1974.'),
];
