import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/level.dart';
import '../games/game.dart';
import '../net/room.dart';
import '../net/talk.dart';
import 'art.dart';
import 'board.dart';
import 'more.dart';
import 'buddy.dart';
import 'chat.dart';
import 'games/bingo_view.dart';
import 'games/doodle_view.dart';
import 'games/guess_view.dart';
import 'games/rps_view.dart';
import 'games/ttt_view.dart';
import 'kit.dart';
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
      return Scaffold(
        body: Backdrop(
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
                                ? _Intro(m, key: ValueKey('intro${m.id}${m.round}'))
                                : KeyedSubtree(
                                    key: ValueKey('${m.id}/${m.round}'),
                                    child: switch (m.kind) {
                                      'ttt' => TttView(m, room),
                                      'bingo' => BingoView(m, room),
                                      'guess' => GuessView(m, room),
                                      'rps' => RpsView(m, room),
                                      _ => DoodleView(m, room),
                                    },
                                  ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),
              ),
              if (m.phase == Phase.roundEnd) ...[
                if (_word(m) case (final word, final color)?)
                  Positioned.fill(
                    child: Align(
                      alignment: const Alignment(0, -.12),
                      child: Slam(word, color, key: ValueKey('slam${m.round}')),
                    ),
                  ),
                _RoundEnd(m, room, key: ValueKey('end${m.round}')),
              ],
              if (m.phase == Phase.matchEnd) _MatchEnd(m, room, talk, solo: solo, onLeave: onLeave),
            ],
          ),
        ),
      );
    },
  );
}

extension on GameScreen {
  bool _lost(MatchView m) => m.phase == Phase.roundEnd && m.seats.contains(room.me.id) && (m.winners?.isNotEmpty ?? false) && !m.winners!.contains(room.me.id);

  /// What slams onto the screen when a round is over. Watchers get nothing.
  (String, Color)? _word(MatchView m) {
    final w = m.winners ?? const <String>[];
    if (!m.seats.contains(room.me.id)) return null;
    String of(List<String> all) => all[m.round % all.length];
    if (w.isEmpty) return (of(const ['Tie!', 'Nobody!']), C.violet);
    if (_lost(m)) return (of(const ['Oof!', 'Ouch!', 'Arre!', 'Nope!']), C.coral);
    return (of(const ['Yes!', 'Boom!', 'Shabash!', 'Easy!']), const Color(0xFF17995E));
  }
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
          child: ValueListenableBuilder(
            valueListenable: room.net,
            builder: (_, net, _) =>
                net == Net.off ? Text(infoOf(m.kind).name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(15, weight: 650)) : ServerLight(room),
          ),
        ),
        Group([
          ChatDot(room, size: 36, bg: bare),
          SoundDot(room, size: 36),
          MicDot(room, talk, size: 36, bg: bare),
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

Widget clock(MatchView m, {double size = 40}) => m.endsAt != null && m.phase == Phase.play && !(m.kind == 'rps' && m.g?['show'] == true)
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
    final speaking = id == room.me.id ? talk.micOn : talk.live.contains(id);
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
            child: Text(
              m.round == 1 ? infoOf(m.kind).name : (m.round > m.bestOf ? 'Decider' : 'Round ${m.round}'),
              textAlign: TextAlign.center,
              style: T.display(38),
            ),
          ),
          Rise(index: 4, child: Text(m.round >= m.bestOf && m.bestOf > 1 ? 'This one settles it' : infoOf(m.kind).tagline, style: T.body(17, weight: 540))),
          const SizedBox(height: 60),
        ],
      ),
    ),
  );
}

/// A short card at the bottom; the board stays visible above it.
class _RoundEnd extends StatelessWidget {
  const _RoundEnd(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;

  @override
  Widget build(BuildContext context) {
    final w = m.winners ?? const <String>[], mine = w.contains(room.me.id), me = room.me.id;
    // Everyone who tapped is ready; once all people are, the round starts at once.
    final ready = (m.j['ready'] as List? ?? const []).cast<String>(), went = ready.contains(me);
    final canGo = m.seats.contains(me) && !went;
    final waiting = went
        ? [
            for (final s in m.seats)
              if (!ready.contains(s) && !(room.player(s)?.isBot ?? false)) s,
          ]
        : const <String>[];
    final String title;
    if (w.isEmpty) {
      title = 'Nobody takes it';
    } else if (w.length > 1) {
      title = 'Shared round';
    } else {
      title = mine ? 'Your round' : '${nameOf(room, w.first)} takes it';
    }
    return Stack(
      children: [
        if (mine) const Positioned.fill(child: Confetti()),
        Align(
          alignment: Alignment.bottomCenter,
          child: Rise(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 536),
              padding: EdgeInsets.fromLTRB(12, 0, 12, 12 + MediaQuery.paddingOf(context).bottom),
              child: Tap(
                label: 'Next round',
                onTap: canGo ? () => room.act(const {'next': true}) : null,
                child: Glass(
                  radius: 32,
                  blur: true,
                  fill: .86,
                  pad: const EdgeInsets.fromLTRB(12, 10, 18, 10),
                  child: Row(
                    children: [
                      for (final id in w.take(3)) Buddy(room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: 66, mood: Mood.cheer),
                      if (w.isEmpty) Buddy(room.me.look, size: 66, mood: Mood.shock),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.display(22)),
                            Text(
                              m.kind == 'guess'
                                  ? 'The number was ${m.g?['secret']}'
                                  : waiting.isEmpty
                                  ? canGo
                                        ? 'Tap for the next round'
                                        : 'Next round in a moment'
                                  : 'Waiting for ${waiting.length == 1 ? nameOf(room, waiting.first) : '${waiting.length} others'}',
                              style: T.body(15, color: C.dim),
                            ),
                          ],
                        ),
                      ),
                      if (canGo) ...[const SizedBox(width: 8), const Icon(SolarIconsBold.roundAltArrowRight, size: 34)],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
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
                      const SizedBox(height: 14),
                    ],
                  ),
                ),
              ),
              if (won) const Positioned.fill(child: Confetti()),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 6,
                right: 14,
                child: Row(children: [MicDot(room, talk, size: 42), const SizedBox(width: 6), ChatDot(room, size: 42)]),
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
