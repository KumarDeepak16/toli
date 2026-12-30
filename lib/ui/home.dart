import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/level.dart';
import '../core/usage.dart';
import '../games/game.dart';
import '../net/room.dart';
import 'art.dart';
import 'buddy.dart';
import 'game_grid.dart';
import 'join.dart';
import 'hello.dart';
import 'kit.dart';
import 'online.dart';
import 'profile.dart';
import 'room_screen.dart';
import 'rooms.dart';
import 'settings.dart';
import 'setup.dart';
import 'stats.dart';
import 'theme.dart';

/// CPU players, from kind to ruthless.
const rivals = [
  (name: 'GoluGlitch', look: [1, 1, 3, 3, 0], line: 'Easy. Runs on low battery.'),
  (name: 'PinkyPixel', look: [6, 2, 0, 1, 8], line: 'Medium. Smiles, then beats you.'),
  (name: 'ChachaChip', look: [7, 7, 0, 2, 7], line: 'Hard. Has seen every move since 1974.'),
];

/// Opens the room of this phone, while the home screen is there.
VoidCallback? openMyRoom;

/// Shows the friends of this phone, while the home screen is there.
VoidCallback? openMyGang;

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;
  late final Timer _first;

  @override
  void initState() {
    super.initState();
    // After the screen has settled.
    _first = Timer(const Duration(seconds: 2), _hello);
    Usage.letters.addListener(_hello);
    openMyRoom = _host;
    openMyGang = _gang;
    Reach.news.addListener(refresh);
    unawaited(Usage.hello());
  }

  @override
  void dispose() {
    _first.cancel();
    Usage.letters.removeListener(_hello);
    openMyRoom = openMyGang = null;
    Reach.news.removeListener(refresh);
    super.dispose();
  }

  void _hello() => mounted && !_first.isActive ? sayHello(context) : null;

  void refresh() => mounted ? setState(() {}) : null;

  Future<void> _go(Widget w) async {
    await Navigator.push(context, screen<void>(w));
    refresh();
    _hello();
  }

  Future<void> _host({bool chat = false, Player? call, String? half}) async {
    final near = half != null;
    Device.call<void>('ask');
    // One room for each phone: it opens again, unless there is none yet.
    final mine = store.rooms.firstOrNull;
    // Whoever is met online gets a room of its own, not the code and the chat that friends have.
    final guests = near ? newHost() : null;
    guests?.me.no = null;
    final room = (guests != null ? enter(guests, passing: true) : (mine == null ? enter(newHost()) : await reopen(mine)))..chatFirst = chat;
    (near ? room.open() : openServer(room)).then((ok) {
      if (!ok && currentRoom.value == room) {
        toast('No Wi-Fi or internet found. You can still play the CPU', icon: SolarIconsOutline.dangerCircle, color: C.coral);
      }
    });
    if (call != null) callFriend(room, call, half: half);
    if (mounted) await _go(const RoomScreen());
  }

  /// The chat button and the row on home both lead here.
  Future<void> _gang() async {
    final pick = await showGang(context);
    if (pick != null && mounted) return _host(chat: pick.call == null, call: pick.call);
    refresh();
  }

  Future<void> _solo(GameInfo g) async {
    final s = await sheet<Setup>(context, (_) => SetupSheet(g, solo: true));
    if (s == null || !mounted) return;
    final room = enter(newHost());
    for (var i = 0; i < s.cpus; i++) {
      final r = rivals[(s.level + i) % rivals.length];
      room.addBot(r.name, r.look, s.level);
    }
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
                child: GestureDetector(
                  // Rows that scroll sideways keep their swipes.
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0, to = _tab + (v < 0 ? 1 : -1);
                    if (v.abs() > 350 && to >= 0 && to < _Nav._items.length) setState(() => _tab = to);
                  },
                  child: IndexedStack(
                    index: _tab,
                    children: [
                      for (final (i, w) in [
                        _Play(
                          onHost: _host,
                          onChat: _gang,
                          onJoin: () => showJoin(context).then((_) => refresh()),
                          onSolo: _solo,
                          onMe: () => _go(const ProfileEdit()),
                        ),
                        OnlineTab(
                          onPlay: (n) => _host(call: n.who, half: n.half),
                          onChanged: refresh,
                        ),
                        StatsTab(key: ValueKey('stats${store.history.length}')),
                        SettingsTab(onChanged: refresh),
                      ].indexed)
                        TickerMode(enabled: i == _tab, child: w),
                    ],
                  ),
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
    (SolarIconsBold.usersGroupRounded, SolarIconsOutline.usersGroupRounded, 'Online'),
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
                width: i == tab ? 116 : 56,
                decoration: BoxDecoration(color: i == tab ? C.ink : const Color(0x00FFFFFF), borderRadius: BorderRadius.circular(27)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ValueListenableBuilder(
                      valueListenable: Reach.online,
                      builder: (_, near, icon) => Badge(
                        isLabelVisible: i == 1 && i != tab && near.$1.isNotEmpty,
                        label: Text('${near.$1.length}'),
                        backgroundColor: C.green,
                        child: icon,
                      ),
                      child: Icon(i == tab ? on : off, size: 23, color: i == tab ? C.paper : C.ink),
                    ),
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
    final me = store.profile!, last = store.lastRoom, friends = store.friends;
    final back = last != null && DateTime.now().difference(last.at) < const Duration(minutes: 15);
    return Fit(
      pad: EdgeInsets.zero,
      child: ListView(
        // Padding inside the list, so it does not cut rings and shadows at the sides.
        padding: EdgeInsets.fromLTRB(16, 8, 16, 100 + MediaQuery.paddingOf(context).bottom),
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
                      child: Text(_Sky.now.line, maxLines: 1, style: T.body(16, color: C.dim)),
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
          const SizedBox(height: 6),
          Rise(index: 1, child: _Dare(onSolo)),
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
                Text('Alone or with the CPU', style: T.body(15, color: C.dim)),
              ],
            ),
          ),
          GameGrid(onTap: onSolo),
          const SizedBox(height: 18),
          Rise(
            index: 6,
            child: Tap(
              onTap: onChat,
              label: 'Your gang, ${friends.length} friends',
              child: Glass(
                radius: 26,
                pad: const EdgeInsets.fromLTRB(12, 9, 16, 9),
                child: Row(
                  children: [
                    Buddy(friends.firstOrNull?.look ?? me.look, size: 42, alive: false),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Your gang', style: T.body(16, weight: 680, height: 1.2)),
                          Text(
                            friends.isEmpty ? 'Ping a friend straight into your room' : friends.map((p) => p.name).join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.body(14.5, color: C.dim, height: 1.2),
                          ),
                        ],
                      ),
                    ),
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
            builder: (_, v, _) => CircularProgressIndicator(
              value: v,
              strokeWidth: 3.5,
              strokeAlign: BorderSide.strokeAlignInside,
              strokeCap: StrokeCap.round,
              color: C.sun,
              backgroundColor: const Color(0x1F15141B),
            ),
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

/// The hour the home screen dresses for. Another one in tests.
int Function() hourNow = () => DateTime.now().hour;

/// The sky over the gang: colours from top to foot, the light in it, and what to say.
class _Sky {
  const _Sky(this.top, this.low, this.light, this.at, this.line, {this.night = false});
  final Color top, low, light;

  /// Where the sun or the moon stands, as parts of the card.
  final Offset at;
  final String line;
  final bool night;

  static _Sky get now => switch (hourNow()) {
    >= 5 && < 11 => const _Sky(Color(0xFFFFD9A0), Color(0xFFFFEFC9), Color(0xFFFFB83D), Offset(.16, .34), 'First chai, then who rolls first?'),
    >= 11 && < 16 => const _Sky(Color(0xFF9FD8FF), Color(0xFFDDF3FF), Color(0xFFFFD34E), Offset(.86, .17), 'Lunch break. One quick round?'),
    >= 16 && < 20 => const _Sky(Color(0xFFFF9E8A), Color(0xFFFFD6A1), Color(0xFFFFE08A), Offset(.84, .38), 'Work is over. Let it be war.'),
    _ => const _Sky(Color(0xFF221F47), Color(0xFF5A4B9C), Color(0xFFFFF0C2), Offset(.86, .18), 'Just one more game. Sure.', night: true),
  };
}

/// The gang under today's sky, and the ways into a room.
class _Hero extends StatelessWidget {
  const _Hero({required this.onHost, required this.onJoin});
  final VoidCallback onHost, onJoin;

  @override
  Widget build(BuildContext context) {
    final sky = _Sky.now, ink = sky.night ? C.paper : C.ink;
    return ClipRRect(
      borderRadius: BorderRadius.circular(34),
      child: CustomPaint(
        painter: _SkyPainter(sky),
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Column(
              children: [
                const SizedBox(height: 16),
                Text('Get the gang in', style: T.display(31, color: ink)),
                Text('Your phone is the server', style: T.body(15, weight: 560, color: ink)),
                const SizedBox(height: 6),
                const _Gang(),
                // Room for the buttons. The gang stands behind the hill.
                const SizedBox(height: 50),
              ],
            ),
            const Positioned(left: 0, right: 0, bottom: 0, height: 84, child: CustomPaint(painter: _Hill())),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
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
      ),
    );
  }
}

/// Painted once: a gradient, a sun or a moon with its glow, and clouds or stars.
class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.sky);
  final _Sky sky;

  @override
  void paint(Canvas c, Size s) {
    final all = Offset.zero & s, o = Offset(sky.at.dx * s.width, sky.at.dy * s.height), pen = Paint();
    c.drawRect(all, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [sky.top, sky.low]).createShader(all));
    for (final (r, a) in const [(74.0, .10), (50.0, .16), (28.0, 1.0)]) {
      c.drawCircle(o, r, pen..color = sky.light.withValues(alpha: a));
    }
    if (sky.night) {
      // A bite out of the circle makes the moon.
      c.drawCircle(o + const Offset(-11, -7), 24, pen..color = Color.lerp(sky.top, sky.low, .12)!);
      for (final (x, y, r) in const [
        (.08, .12, 1.8),
        (.2, .3, 1.2),
        (.13, .46, 1.5),
        (.34, .08, 1.2),
        (.68, .07, 1.6),
        (.72, .34, 1.1),
        (.94, .42, 1.7),
        (.5, .3, 1.0),
      ]) {
        c.drawCircle(Offset(x * s.width, y * s.height), r, pen..color = const Color(0xCCFFFFFF));
      }
      return;
    }
    for (final (x, y, k) in const [(.12, .16, 1.0), (.72, .28, .7), (.36, .34, .6)]) {
      final at = Offset(x * s.width, y * s.height);
      pen.color = const Color(0x8CFFFFFF);
      final cloud = Path()
        ..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: at, width: 62 * k, height: 17 * k), Radius.circular(9 * k)))
        ..addOval(Rect.fromCircle(center: at + Offset(-8 * k, -8 * k), radius: 12 * k))
        ..addOval(Rect.fromCircle(center: at + Offset(10 * k, -6 * k), radius: 9 * k));
      c.drawPath(cloud, pen);
    }
  }

  @override
  bool shouldRepaint(_SkyPainter o) => o.sky != sky;
}

/// The grass they stand behind. It hides where the pictures end.
class _Hill extends CustomPainter {
  const _Hill();

  @override
  void paint(Canvas c, Size s) {
    Path hill(double left, double middle, double right) => Path()
      ..moveTo(0, left)
      ..quadraticBezierTo(s.width / 2, middle, s.width, right)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    c
      ..drawPath(hill(14, -4, 20), Paint()..color = const Color(0xFF8FD977))
      ..drawPath(hill(24, 6, 26), Paint()..color = const Color(0xFF74C95F));
  }

  @override
  bool shouldRepaint(_Hill o) => false;
}

/// One game and one small stake for each day, the same for the whole gang.
class _Dare extends StatelessWidget {
  const _Dare(this.onTap);
  final void Function(GameInfo) onTap;

  static const _all = [
    ('ludo', 'Loser makes the chai.'),
    ('snakes', 'Bitten? Talk in sss till the next roll.'),
    ('doodle', 'Worst drawing becomes a status for an hour.'),
    ('sort', 'Winner is DJ for the evening.'),
    ('tower', 'Under 300 points? Ten squats.'),
    ('bingo', 'Loser texts the winner: you were right.'),
    ('rps', 'Loser gets water for everyone.'),
    ('ttt', 'Loser says boss to the winner all day.'),
    ('ludo', 'Last one home sings one line. Out loud.'),
    ('doodle', 'Draw with the other hand.'),
    ('snakes', 'Winner picks the next film. No complaints.'),
    ('sort', 'No undo today. Be brave.'),
    ('bingo', 'Loser tells one true embarrassing story.'),
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now(), day = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    final (kind, dare) = _all[day % _all.length];
    final g = infoOf(kind);
    return Tap(
      label: "Today's dare, ${g.name}. $dare",
      onTap: () => onTap(g),
      child: SizedBox(
        height: 86,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              top: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(color: const Color(0xFF1E1C2B), borderRadius: BorderRadius.circular(28)),
              ),
            ),
            // It leans out of the card.
            Positioned(left: 10, top: -2, child: Transform.rotate(angle: -.08, child: GameArt(kind, size: 82))),
            Positioned(
              left: 104,
              right: 56,
              top: 8,
              bottom: 0,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Today's dare", style: T.body(12.5, weight: 700, color: C.sun, height: 1.2)),
                  const SizedBox(height: 2),
                  Text(
                    dare,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(16, weight: 680, color: C.paper, height: 1.18),
                  ),
                ],
              ),
            ),
            const Positioned(
              right: 14,
              top: 29,
              child: DecoratedBox(
                decoration: BoxDecoration(color: C.sun, shape: BoxShape.circle),
                child: Padding(
                  padding: EdgeInsets.all(9),
                  child: Icon(SolarIconsBold.play, size: 18, color: C.ink),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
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
