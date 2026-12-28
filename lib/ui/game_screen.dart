import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/level.dart';
import '../games/arcade.dart';
import '../games/game.dart';
import '../net/room.dart';
import '../net/talk.dart';
import 'art.dart';
import 'board.dart';
import 'more.dart';
import 'buddy.dart';
import 'chat.dart';
import 'games/arcade_view.dart';
import 'games/bingo_view.dart';
import 'games/doodle_view.dart';
import 'games/guess_view.dart';
import 'games/ludo_view.dart';
import 'games/rps_view.dart';
import 'games/ttt_view.dart';
import 'games/ulta_view.dart';
import 'kit.dart';
import 'people.dart';
import 'player_card.dart';
import 'theme.dart';
import 'voice.dart';

/// Everything around a board: light, scores, timer, and the round and match endings.
class GameScreen extends StatelessWidget {
  const GameScreen(this.room, this.talk, {super.key, required this.solo, required this.onLeave});
  final Room room;
  final Talk talk;
  final bool solo;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([room.match, room.players]),
    builder: (context, _) {
      final m = room.match.value;
      if (m == null) return const SizedBox();
      final g = m.g, step = g?['step'];
      // Drawing gets the whole screen.
      if (m.kind == 'doodle' && m.phase == Phase.play && (step == 'draw' || step == 'collect') && m.seats.contains(room.me.id)) {
        return DrawScreen(m, room, talk, key: ValueKey('draw${m.id}${m.round}'));
      }
      // So do the games everyone plays at once.
      if (Arcade.kinds.contains(m.kind) && m.phase != Phase.intro && g != null) {
        return Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: ArcadeView(m, room, talk, key: ValueKey('${m.id}/${m.round}'), onLeave: onLeave),
              ),
              ..._after(m),
            ],
          ),
        );
      }
      // Drawings and songs stay up for a while. Those who have seen enough tap, and all together move on.
      final look = m.phase == Phase.roundEnd && Match.lookMs.containsKey(m.kind) && m.seats.contains(room.me.id);
      final went = look && (m.j['ready'] as List? ?? const []).contains(room.me.id);
      // Rewind types and records at the bottom, so there the dock is one button above that.
      final floats = m.kind == 'ulta';
      return Scaffold(
        body: GestureDetector(
          onTap: look && !went ? () => room.act(const {'next': true}) : null,
          child: Backdrop(
            C.round(m.kind, m.id, m.round),
            strong: true,
            child: Stack(
              children: [
                SafeArea(
                  child: Shake(
                    on: _lost(m),
                    child: Fit(
                      pad: const EdgeInsets.symmetric(horizontal: 14),
                      child: Column(
                        children: [
                          const SizedBox(height: 4),
                          _Header(m, room, talk, onLeave: onLeave),
                          const SizedBox(height: 8),
                          Seats(m, room, talk),
                          const SizedBox(height: 8),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: Ease.base,
                              switchInCurve: Ease.out,
                              child: m.phase == Phase.intro || g == null
                                  ? (m.round == 1 ? _Intro(m, key: ValueKey('intro${m.id}')) : const SizedBox.expand())
                                  : KeyedSubtree(
                                      key: ValueKey('${m.id}/${m.round}'),
                                      child: switch (m.kind) {
                                        'ttt' => TttView(m, room),
                                        'bingo' => BingoView(m, room),
                                        'guess' => GuessView(m, room),
                                        'ludo' => LudoView(m, room),
                                        'ulta' => UltaView(m, room),
                                        'rps' => RpsView(m, room),
                                        _ => DoodleView(m, room),
                                      },
                                    ),
                            ),
                          ),
                          if (look) Text(went ? 'Waiting for the others' : 'Tap to go on', style: T.body(15, weight: 640)),
                          if (Dock.fits(context) && !floats) ...[const SizedBox(height: 8), Dock(room, talk)],
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                  ),
                ),
                if (floats && Dock.fits(context) && MediaQuery.viewInsetsOf(context).bottom == 0)
                  Positioned(right: 14, bottom: MediaQuery.paddingOf(context).bottom + 74, child: FloatDock(room, talk)),
                ..._after(m),
              ],
            ),
          ),
        ),
      );
    },
  );
}

extension on GameScreen {
  /// What lies over a board: the party, the flash between rounds, and the end.
  List<Widget> _after(MatchView m) => [
    if (m.phase == Phase.roundEnd && m.winners!.contains(room.me.id)) Positioned.fill(child: Confetti(Party.of(m), key: ValueKey('party${m.round}'))),
    if (m.round > 1 && (m.phase == Phase.intro || m.phase == Phase.play)) Positioned.fill(child: _Flash(m, room, key: ValueKey('flash${m.id}${m.round}'))),
    if (m.phase == Phase.matchEnd) _MatchEnd(m, room, talk, solo: solo, onLeave: onLeave),
  ];

  bool _lost(MatchView m) => m.phase == Phase.roundEnd && m.seats.contains(room.me.id) && (m.winners?.isNotEmpty ?? false) && !m.winners!.contains(room.me.id);
}

String nameOf(Room r, String id) => id == r.me.id ? 'You' : r.player(id)?.name ?? 'Someone';

/// One line of text: whose move it is, or what to do.
class Status extends StatelessWidget {
  const Status(this.text, {super.key, this.sub});
  final String text;
  final String? sub;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: AnimatedSwitcher(
      duration: Ease.fast,
      child: Column(
        key: ValueKey(text),
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(child: Text(text, maxLines: 1, style: T.display(25))),
          if (sub != null) Text(sub!, textAlign: TextAlign.center, maxLines: 2, style: T.body(15, weight: 540)),
        ],
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.m, this.room, this.talk, {required this.onLeave});
  final MatchView m;
  final Room room;
  final Talk talk;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: Row(
      children: [
        Dot(SolarIconsOutline.altArrowLeft, 'Leave game', size: 40, onTap: onLeave),
        const SizedBox(width: 10),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            // Small phones have all the buttons up here and no room for a name.
            child: Text(Dock.fits(context) ? infoOf(m.kind).name : '', style: T.body(16, weight: 660)),
          ),
        ),
        // Nothing in a CPU game, where no server runs.
        ValueListenableBuilder(valueListenable: room.net, builder: (_, net, _) => net == Net.off ? const SizedBox() : NetDot(room)),
        const SizedBox(width: 8),
        Group([
          if (!Dock.fits(context)) ...[MicDot(room, talk, size: 36, bg: bare), SoundDot(room, size: 36), ChatDot(room, size: 36, bg: bare)],
          MoreDot(room, kind: m.kind, size: 36, onLeave: onLeave),
        ]),
      ],
    ),
  );
}

/// The timer, and under it one dot for each round: done, now, still to come.
class _Clock extends StatelessWidget {
  const _Clock(this.m);
  final MatchView m;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      clock(m, size: 48),
      const SizedBox(height: 6),
      Semantics(
        label: 'Round ${m.round} of ${m.bestOf}',
        excludeSemantics: true,
        child: SizedBox(
          height: 8,
          child: m.bestOf == 1
              ? null
              : m.round > m.bestOf
              ? FittedBox(child: Text('Decider', style: T.body(12, weight: 700, height: 1)))
              : m.bestOf > 7
              ? FittedBox(child: Text('${m.round} of ${m.bestOf}', style: T.body(12, weight: 700, height: 1)))
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 1; i <= m.bestOf; i++)
                      AnimatedContainer(
                        duration: Ease.slow,
                        curve: Ease.out,
                        width: i == m.round ? 15 : 7,
                        height: 7,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(color: i <= m.round ? C.ink : const Color(0x3315141B), borderRadius: BorderRadius.circular(4)),
                      ),
                  ],
                ),
        ),
      ),
    ],
  );
}

Widget clock(MatchView m, {double size = 40}) =>
    m.endsAt != null && m.phase == Phase.play && !(m.kind == 'rps' && m.g?['show'] == true) && !const ['busy', 'load', 'go'].contains(m.g?['step'])
    ? Countdown(endsAt: m.endsAt!, span: m.span, size: size)
    : SizedBox.square(dimension: size);

/// The table: everyone as a face with their score. Only the player whose turn
/// it is opens up to show a name, so eight people take no more room than two.
class Seats extends StatelessWidget {
  const Seats(this.m, this.room, this.talk, {super.key});
  final MatchView m;
  final Room room;
  final Talk talk;

  static const height = 64.0, pill = 50.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: talk,
    builder: (context, _) => SizedBox(height: height, child: m.all.length == 2 ? _duel(context) : _table()),
  );

  bool _here(String id) => m.seats.contains(id) && (room.player(id)?.online ?? false);
  String? get _turn => m.phase == Phase.play ? (m.g?['turn'] as String?) : null;

  Mood _mood(String id) {
    final won = m.phase == Phase.matchEnd ? m.champs : m.winners;
    if (!_here(id)) return Mood.sleep;
    if (won == null) return _turn == id ? Mood.think : Mood.idle;
    if (won.contains(id)) return Mood.cheer;
    return won.isEmpty ? Mood.idle : Mood.sad;
  }

  Widget _face(String id, double size, {bool score = true}) {
    final speaking = id == room.me.id ? talk.micOn && !talk.hush : talk.live.contains(id) && !talk.silent.contains(id);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedOpacity(
            duration: Ease.base,
            opacity: _here(id) ? 1 : .4,
            child: Buddy(room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: size, mood: _mood(id)),
          ),
          if (score)
            Positioned(
              right: -3,
              bottom: -2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(9)),
                child: Text('${m.wins[id] ?? 0}', style: T.body(11.5, weight: 700, color: C.paper, height: 1)),
              ),
            ),
          if (speaking)
            Positioned(
              left: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: C.coral, shape: BoxShape.circle),
                child: const Icon(SolarIconsBold.microphone, size: 10, color: C.paper),
              ),
            ),
        ],
      ),
    );
  }

  String _label(String id) => '${nameOf(room, id)}, ${m.wins[id] ?? 0} rounds won${_turn == id ? ', playing now' : ''}${_here(id) ? '' : ', away'}';

  Widget _duel(BuildContext context) {
    Widget side(BuildContext context, String id, {required bool flip}) => Expanded(
      child: Tap(
        label: _label(id),
        onTap: () => _open(context, id),
        child: AnimatedOpacity(
          duration: Ease.base,
          opacity: _turn == null || _turn == id ? 1 : .5,
          child: Row(
            textDirection: flip ? TextDirection.rtl : TextDirection.ltr,
            children: [
              _face(id, 46, score: false),
              const SizedBox(width: 9),
              // Name over score, so a long name gets the whole width and shrinks before it is cut.
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  textDirection: TextDirection.ltr,
                  crossAxisAlignment: flip ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(nameOf(room, id), style: T.body(15, weight: 640, height: 1.15)),
                    ),
                    Text('${m.wins[id] ?? 0}', style: T.count(25)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        side(context, m.all[0], flip: false),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: _Clock(m)),
        side(context, m.all[1], flip: true),
      ],
    );
  }

  Widget _table() => Row(
    children: [
      Expanded(
        child: _Strip(ids: m.all, active: _turn, label: _label, face: (id) => _face(id, 42), name: (id) => nameOf(room, id), onTap: (c, id) => _open(c, id)),
      ),
      const SizedBox(width: 8),
      _Clock(m),
    ],
  );

  void _open(BuildContext context, String id) {
    final p = id == room.me.id ? room.me : room.player(id);
    if (p != null) showPlayer(context, p);
  }
}

/// Faces in a row. Few are centred, many scroll sideways, and whoever is up
/// slides into view and shows a name.
class _Strip extends StatefulWidget {
  const _Strip({required this.ids, required this.active, required this.label, required this.face, required this.name, required this.onTap});
  final List<String> ids;
  final String? active;
  final String Function(String) label, name;
  final Widget Function(String) face;
  final void Function(BuildContext, String) onTap;
  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> {
  static const _slot = 54.0, _open = 84.0;
  final _c = ScrollController();

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(_Strip old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _follow();
  }

  void _follow() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final i = widget.ids.indexOf(widget.active ?? '');
    if (i < 0 || !_c.hasClients) return;
    final p = _c.position,
        to = (i * _slot + (_slot + _open) / 2 - p.viewportDimension / 2)
            .clamp(0.0, max<double>(0, widget.ids.length * _slot + _open - p.viewportDimension))
            .toDouble();
    _c.animateTo(to, duration: Ease.slow, curve: Ease.out);
  });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, b) => ShaderMask(
      // Faces fade out at the edge, which says there are more.
      shaderCallback: (r) =>
          const LinearGradient(colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], stops: [0, .03, .95, 1]).createShader(r),
      blendMode: BlendMode.dstIn,
      child: SingleChildScrollView(
        controller: _c,
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: b.maxWidth),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final id in widget.ids)
                Tap(
                  onTap: () => widget.onTap(context, id),
                  label: widget.label(id),
                  child: AnimatedContainer(
                    duration: Ease.base,
                    curve: Ease.out,
                    width: _slot + (widget.active == id ? _open : 0),
                    height: Seats.pill,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: widget.active == id ? C.paper : const Color(0x00FFFFFF),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [BoxShadow(color: Color(widget.active == id ? 0x1F2A2550 : 0x002A2550), blurRadius: 12, offset: const Offset(0, 4))],
                    ),
                    child: Row(
                      children: [
                        widget.face(id),
                        if (widget.active == id)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 9),
                              child: Text(
                                widget.name(id),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.fade,
                                style: T.body(14.5, weight: 680, height: 1.1),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Intro extends StatelessWidget {
  const _Intro(this.m, {super.key});
  final MatchView m;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        children: [
          Rise(child: GameArt(m.kind, size: 190)),
          const SizedBox(height: 10),
          Rise(
            index: 2,
            child: Text(infoOf(m.kind).name, textAlign: TextAlign.center, style: T.display(38)),
          ),
          Rise(index: 4, child: Text(infoOf(m.kind).tagline, style: T.body(17, weight: 540))),
          const SizedBox(height: 60),
        ],
      ),
    ),
  );
}

/// Between two rounds, like in a fighting game: a sheet of colour sweeps over the board, the winner jumps
/// up in front of a turning sun, and it sweeps off. The new round begins under it.
class _Flash extends StatefulWidget {
  const _Flash(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;
  @override
  State<_Flash> createState() => _FlashState();
}

class _FlashState extends State<_Flash> with SingleTickerProviderStateMixin {
  // Anyone who comes back in the middle of a round has missed it.
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900), value: widget.m.phase == Phase.intro ? 0 : 1)..forward();
  late final Widget _card = _build();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Comes up a little late, out of nothing much, with a small bounce.
  Widget _pop(double from, Widget child, {double rise = 26, double small = .8}) => AnimatedBuilder(
    animation: _c,
    child: RepaintBoundary(child: child),
    builder: (_, child) {
      final t = Calm.on.value ? 1.0 : ((_c.value - from) / .2).clamp(0.0, 1.0), k = Ease.pop.transform(t);
      return Opacity(
        opacity: (t * 2.5).clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, rise * (1 - k)),
          child: Transform.scale(scale: small + (1 - small) * k, child: child),
        ),
      );
    },
  );

  Widget _build() {
    final m = widget.m, room = widget.room, w = m.last, color = C.game(m.kind);
    List<int> look(String id) => room.player(id)?.look ?? const [0, 0, 0, 0, 0];
    final heroes = (w.isEmpty ? m.all : w).take(3).toList(), size = const [250.0, 170.0, 128.0][heroes.length - 1];
    final said = switch (w) {
      [] => m.kind == 'ulta' ? 'No point!' : 'Tie!',
      [final one] => one == room.me.id ? 'You win!' : '${nameOf(room, one)} wins!',
      _ => 'Shared win!',
    };
    return ColoredBox(
      color: color,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _Sun(_c, C.tint(color, .16))),
          SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 3),
                _pop(
                  .08,
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [for (final id in heroes) Buddy(look(id), size: size, disc: false, mood: w.isEmpty ? Mood.shock : Mood.cheer)],
                    ),
                  ),
                  rise: 90,
                  small: .6,
                ),
                const SizedBox(height: 10),
                _pop(
                  .17,
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: FittedBox(
                      child: Text(said, style: T.display(64, color: C.paper)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _pop(
                  .25,
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 9, 22, 9),
                    decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(30)),
                    child: Text(
                      m.round > m.bestOf
                          ? 'Decider'
                          : m.round == m.bestOf
                          ? 'Last round'
                          : 'Round ${m.round}',
                      style: T.display(24),
                    ),
                  ),
                ),
                const Spacer(flex: 3),
                _pop(
                  .32,
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 52),
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final id in m.all)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Buddy(look(id), size: 34, alive: false),
                              const SizedBox(width: 6),
                              Text('${m.wins[id] ?? 0}', style: T.count(19).copyWith(color: C.paper)),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 26),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _c,
      child: _card,
      builder: (_, child) {
        final t = _c.value;
        if (t == 1) return const SizedBox();
        final come = Ease.out.transform((t / .2).clamp(0, 1)), go = Curves.easeInCubic.transform(((t - .84) / .16).clamp(0, 1));
        return Calm.on.value ? Opacity(opacity: come * (1 - go), child: child) : ClipPath(clipper: _Sweep(come, go), child: child);
      },
    ),
  );
}

/// Broad rays that turn slowly behind the winner.
class _Sun extends CustomPainter {
  _Sun(this.t, this.color) : super(repaint: t);
  final Animation<double> t;
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    const n = 12;
    final r = s.longestSide, rays = Path();
    for (var i = 0; i < n; i++) {
      final a = i * 2 * pi / n;
      rays.addPolygon([Offset.zero, Offset.fromDirection(a, r), Offset.fromDirection(a + pi / n, r)], true);
    }
    c
      ..translate(s.width / 2, s.height * .4)
      ..rotate(Calm.on.value ? 0 : t.value * .5)
      ..drawPath(rays, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Sun old) => old.color != color;
}

/// A slanted window that opens from the left and closes to the right.
class _Sweep extends CustomClipper<Path> {
  const _Sweep(this.come, this.go);
  final double come, go;
  @override
  Path getClip(Size s) {
    final lean = s.height * .22, full = s.width + lean, a = full * go, b = full * come;
    return Path()..addPolygon([Offset(a, 0), Offset(b, 0), Offset(b - lean, s.height), Offset(a - lean, s.height)], true);
  }

  @override
  bool shouldReclip(_Sweep old) => old.come != come || old.go != go;
}

class _MatchEnd extends StatelessWidget {
  const _MatchEnd(this.m, this.room, this.talk, {required this.solo, required this.onLeave});
  final MatchView m;
  final Room room;
  final Talk talk;
  final bool solo;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final me = room.me.id, tie = m.champs.isEmpty, won = m.champs.contains(me);
    final hero = tie || won ? me : m.champs.first;
    final String title, sub;
    if (tie) {
      (title, sub) = ('Dead even', 'Nobody blinked.');
    } else if (m.champs.length > 1) {
      (title, sub) = ('Shared crown', m.champs.map((c) => nameOf(room, c)).join(' and '));
    } else {
      (title, sub) = won ? ('You win', 'Take a bow.') : ('${nameOf(room, hero)} wins', room.isHost ? 'You can still get even.' : 'Ask for a rematch.');
    }
    final order = [...m.all]..sort((a, b) => (m.wins[b] ?? 0).compareTo(m.wins[a] ?? 0));
    return Positioned.fill(
      child: Material(
        child: Backdrop(
          C.game(m.kind),
          strong: true,
          child: Stack(
            children: [
              SafeArea(
                child: Fit(
                  pad: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    children: [
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              children: [
                                Rise(child: Buddy(room.player(hero)?.look ?? room.me.look, size: 220, disc: false, mood: tie ? Mood.shock : Mood.cheer)),
                                const SizedBox(height: 6),
                                Rise(
                                  index: 1,
                                  child: FittedBox(child: Text(title, style: T.display(44))),
                                ),
                                Rise(
                                  index: 2,
                                  child: Text(sub, textAlign: TextAlign.center, style: T.body(17, weight: 540)),
                                ),
                                if (m.all.contains(me)) const _Earned(),
                                const SizedBox(height: 16),
                                Rise(
                                  index: 3,
                                  child: Glass(
                                    radius: 28,
                                    pad: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
                                    child: Column(
                                      children: [
                                        for (final id in order)
                                          Padding(
                                            padding: const EdgeInsets.symmetric(vertical: 5),
                                            child: Row(
                                              children: [
                                                Buddy(room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: 42, alive: false),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Text(nameOf(room, id), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(17, weight: 620)),
                                                ),
                                                if (m.champs.contains(id))
                                                  const Padding(
                                                    padding: EdgeInsets.only(right: 10),
                                                    child: Icon(SolarIconsBold.crownMinimalistic, size: 22, color: C.sun),
                                                  ),
                                                Text('${m.wins[id] ?? 0}', style: T.count(23)),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (room case final HostRoom h) ...[
                        Pill('Rematch', icon: SolarIconsBold.restart, onTap: h.rematch),
                        const SizedBox(height: 8),
                        Pill(solo ? 'Done' : 'Pick another game', color: C.paper, onTap: solo ? onLeave : h.endMatch),
                      ] else
                        SizedBox(
                          height: 56,
                          child: Center(child: Text('Waiting for the host', style: T.body(17, weight: 600))),
                        ),
                      if (Dock.fits(context)) ...[const SizedBox(height: 14), Dock(room, talk)],
                      const SizedBox(height: 14),
                    ],
                  ),
                ),
              ),
              if (won) Positioned.fill(child: Confetti(Party.of(m))),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 6,
                right: 14,
                child: Group([
                  if (!Dock.fits(context)) ...[MicDot(room, talk, size: 40, bg: bare), ChatDot(room, size: 40, bg: bare)],
                  MoreDot(room, size: 40, onLeave: onLeave),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Points from this match, counted up, with the level bar.
class _Earned extends StatelessWidget {
  const _Earned();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([earned, leveledUp]),
    builder: (_, _) {
      final score = store.score, level = Level.of(score), up = leveledUp.value == level;
      return Rise(
        index: 3,
        child: Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(24)),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      up ? 'Level up! ${Level.title(level)} $level' : '${Level.title(level)}, level $level',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.body(16, weight: 680),
                    ),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: earned.value.toDouble()),
                    duration: Calm.on.value ? Duration.zero : const Duration(milliseconds: 900),
                    curve: Ease.out,
                    builder: (_, v, _) => Text('+${v.round()}', style: T.count(22, color: const Color(0xFF13834F))),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              LevelBar(score),
            ],
          ),
        ),
      );
    },
  );
}

/// How far to the next level.
class LevelBar extends StatelessWidget {
  const LevelBar(this.score, {super.key});
  final int score;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '${(Level.progress(score) * 100).round()} percent to the next level',
    child: ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: Level.progress(score)),
        duration: Calm.on.value ? Duration.zero : const Duration(milliseconds: 900),
        curve: Ease.out,
        builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 10, color: C.sun, backgroundColor: const Color(0x1F15141B)),
      ),
    ),
  );
}

/// Keeps the board square and as big as the space allows.
class Board extends StatelessWidget {
  const Board({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Flexible(
    child: Center(child: AspectRatio(aspectRatio: 1, child: child)),
  );
}

bool isMyTurn(MatchView m, Room r) => m.phase == Phase.play && m.g?['turn'] == r.me.id;

void nope(String why) {
  Buzz.bad();
  Sound.play('error', .5);
  toast(why, icon: SolarIconsOutline.dangerCircle, color: C.ink);
}
