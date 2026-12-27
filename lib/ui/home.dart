import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/level.dart';
import '../games/game.dart';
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
    final me = store.profile!, last = store.lastRoom;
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
              Pill('Chat', icon: SolarIconsBold.chatRoundLine, color: C.paper, small: true, wide: false, onTap: onChat),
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
        ],
      ),
    );
  }
}

/// Your face inside a ring of beads that fill up towards the next level. The
/// level sits in a small gem below.
class _Me extends StatelessWidget {
  const _Me(this.look, this.score);
  final List<int> look;
  final int score;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: Level.progress(score)),
    duration: Calm.on.value ? Duration.zero : const Duration(milliseconds: 1100),
    curve: Ease.out,
    child: Center(child: Buddy(look, size: 58)),
    builder: (_, v, child) => SizedBox.square(
      dimension: 76,
      child: CustomPaint(painter: _Beads(v), foregroundPainter: _Gem(Level.of(score)), child: child),
    ),
  );
}

class _Beads extends CustomPainter {
  _Beads(this.v);
  final double v;
  static const n = 21;

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero), r = s.width / 2 - 4;
    // Clockwise from one side of the gem round to the other.
    const gap = .52;
    for (var i = 0; i < n; i++) {
      final at = Offset.fromDirection(pi / 2 + gap + (2 * pi - 2 * gap) * i / (n - 1)), full = (v * n - i).clamp(0.0, 1.0);
      c.drawCircle(o + at * r, 2.3 + full * 1.0, Paint()..color = Color.lerp(const Color(0x2615141B), C.sun, full)!);
    }
  }

  @override
  bool shouldRepaint(_Beads o) => o.v != v;
}

class _Gem extends CustomPainter {
  _Gem(this.level);
  final int level;

  @override
  void paint(Canvas c, Size s) {
    c.translate(s.width / 2, s.height - 10);
    Path shape(List<Offset> p) => Path()..addPolygon(p, true);
    const l = Offset(-15, -3), tl = Offset(-9, -11), tr = Offset(9, -11), rr = Offset(15, -3), tip = Offset(0, 13);
    final body = shape(const [l, tl, tr, rr, tip]);
    c
      ..drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 5
          ..color = C.paper,
      )
      ..drawPath(body, Paint()..color = C.violet)
      // Facets: lit on the left and top, darker on the right.
      ..drawPath(shape(const [l, tl, Offset(-5, -3)]), Paint()..color = const Color(0xFFB79BFF))
      ..drawPath(shape(const [tl, tr, Offset(5, -3), Offset(-5, -3)]), Paint()..color = const Color(0xFFA584FF))
      ..drawPath(shape(const [rr, Offset(5, -3), tip]), Paint()..color = const Color(0xFF7147DD));
    final t = TextPainter(
      text: TextSpan(
        text: '$level',
        style: T.body(level > 99 ? 9 : 12.5, weight: 760, color: C.paper, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(c, Offset(-t.width / 2, -t.height / 2 - 1.5));
    t.dispose();
  }

  @override
  bool shouldRepaint(_Gem o) => o.level != level;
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
