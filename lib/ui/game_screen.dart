import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../games/game.dart';
import '../net/room.dart';
import '../net/talk.dart';
import 'art.dart';
import 'buddy.dart';
import 'chat.dart';
import 'games/bingo_view.dart';
import 'games/doodle_view.dart';
import 'games/guess_view.dart';
import 'games/rps_view.dart';
import 'games/ttt_view.dart';
import 'kit.dart';
import 'rules.dart';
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
          C.game(m.kind),
          strong: true,
          child: Stack(
            children: [
              SafeArea(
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
              if (m.phase == Phase.roundEnd) _RoundEnd(m, room, key: ValueKey('end${m.round}')),
              if (m.phase == Phase.matchEnd) _MatchEnd(m, room, talk, solo: solo, onLeave: onLeave),
            ],
          ),
        ),
      );
    },
  );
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
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              m.bestOf == 1 ? 'One round' : (m.round > m.bestOf ? 'Decider' : 'Round ${m.round} of ${m.bestOf}'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.body(15, weight: 650),
            ),
          ),
        ),
        Dot(SolarIconsBold.infoCircle, 'Rules', size: 40, onTap: () => showRules(context, m.kind)),
        const SizedBox(width: 6),
        MicDot(room, talk, size: 40),
        const SizedBox(width: 6),
        ChatDot(room, size: 40),
      ],
    ),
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

  static const height = 52.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: talk,
    builder: (_, _) => SizedBox(height: height, child: m.all.length == 2 ? _duel() : _table()),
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
    final lines = (m.g?['lines'] as Map?)?[id] as int?;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedOpacity(
            duration: Ease.base,
            opacity: _here(id) ? 1 : .4,
            // In Bingo the ring fills up, one part per finished line.
            child: CustomPaint(
              foregroundPainter: lines == null ? null : _Progress(lines.clamp(0, 5)),
              child: Padding(
                padding: EdgeInsets.all(lines == null ? 0 : 3),
                child: Buddy(room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: size - (lines == null ? 0 : 6), mood: _mood(id)),
              ),
            ),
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

  Widget _duel() {
    Widget side(String id, {required bool flip}) => Expanded(
      child: Semantics(
        label: _label(id),
        excludeSemantics: true,
        child: AnimatedOpacity(
          duration: Ease.base,
          opacity: _turn == null || _turn == id ? 1 : .5,
          child: Row(
            textDirection: flip ? TextDirection.rtl : TextDirection.ltr,
            children: [
              _face(id, 46, score: false),
              const SizedBox(width: 9),
              Flexible(
                child: Text(nameOf(room, id), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(15, weight: 620, height: 1.15)),
              ),
              const SizedBox(width: 9),
              Text('${m.wins[id] ?? 0}', style: T.count(26)),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        side(m.all[0], flip: false),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: clock(m)),
        side(m.all[1], flip: true),
      ],
    );
  }

  Widget _table() => LayoutBuilder(
    builder: (_, b) {
      final n = m.all.length, free = b.maxWidth - 48;
      // No room for a name on a small phone with a full table: the white seat alone shows the turn.
      final open = _turn == null || (free - 74) / n < 30 ? 0.0 : 74.0, each = (free - open) / n;
      final size = min(44.0, each - 6), slot = min(each, size + 14);
      return Row(
        children: [
          Expanded(
            child: Row(
              mainAxisAlignment: _turn == null ? MainAxisAlignment.center : MainAxisAlignment.start,
              children: [
                for (final id in m.all)
                  Semantics(
                    label: _label(id),
                    excludeSemantics: true,
                    child: AnimatedContainer(
                      duration: Ease.base,
                      curve: Ease.out,
                      width: slot + (_turn == id ? open : 0),
                      height: height - 4,
                      decoration: BoxDecoration(color: _turn == id ? C.paper : const Color(0x00FFFFFF), borderRadius: BorderRadius.circular(26)),
                      child: Row(
                        mainAxisAlignment: _turn == id && open > 0 ? MainAxisAlignment.start : MainAxisAlignment.center,
                        children: [
                          if (_turn == id && open > 0) const SizedBox(width: 4),
                          _face(id, size),
                          if (_turn == id)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(left: 7, right: 4),
                                child: Text(
                                  nameOf(this.room, id),
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.fade,
                                  style: T.body(14, weight: 650, height: 1.1),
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
          const SizedBox(width: 8),
          clock(m),
        ],
      );
    },
  );
}

/// Five arcs around a face.
class _Progress extends CustomPainter {
  _Progress(this.n);
  final int n;
  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(1.5);
    const step = 2 * pi / 5, gap = .22;
    for (var i = 0; i < 5; i++) {
      canvas.drawArc(r, -pi / 2 + i * step + gap / 2, step - gap, false, BuddyPainter.line(3, i < n ? C.ink : const Color(0x2615141B)));
    }
  }

  @override
  bool shouldRepaint(_Progress o) => o.n != n;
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
    final w = m.winners ?? const <String>[], mine = w.contains(room.me.id);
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
                            m.kind == 'guess' ? 'The number was ${m.g?['secret']}. Next round soon' : 'Next round in a moment',
                            style: T.body(15, color: C.dim),
                          ),
                        ],
                      ),
                    ),
                  ],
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
                                const SizedBox(height: 18),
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
  toast(why, icon: SolarIconsBold.dangerCircle, color: C.ink);
}
