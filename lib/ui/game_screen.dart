import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../games/game.dart';
import '../net/room.dart';
import 'art.dart';
import 'buddy.dart';
import 'chat.dart';
import 'games/bingo_view.dart';
import 'games/doodle_view.dart';
import 'games/guess_view.dart';
import 'games/rps_view.dart';
import 'games/ttt_view.dart';
import 'kit.dart';
import 'theme.dart';

/// Everything around a board: colour, scores, timer, and the round and match endings.
class GameScreen extends StatelessWidget {
  const GameScreen(this.room, {super.key, required this.solo, required this.onLeave});
  final Room room;
  final bool solo;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([room.match, room.players]),
    builder: (context, _) {
      final m = room.match.value;
      if (m == null) return const SizedBox();
      final color = C.game(m.kind);
      final g = m.g;
      return Scaffold(
        backgroundColor: color,
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            SafeArea(
              child: Fit(
                pad: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    _Header(m, room, solo: solo, onLeave: onLeave),
                    const SizedBox(height: 8),
                    Seats(m, room),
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
            if (m.phase == Phase.matchEnd) _MatchEnd(m, room, solo: solo, onLeave: onLeave),
          ],
        ),
      );
    },
  );
}

String nameOf(Room r, String id) => id == r.me.id ? 'You' : r.player(id)?.name ?? 'Someone';

/// Big line of text under the scores: whose move it is, or what to do.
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
          FittedBox(child: Text(text, maxLines: 1, style: T.display(30))),
          if (sub != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(sub!, textAlign: TextAlign.center, maxLines: 2, style: T.body(17, weight: 600)),
            ),
        ],
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header(this.m, this.room, {required this.solo, required this.onLeave});
  final MatchView m;
  final Room room;
  final bool solo;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Dot(SolarIconsOutline.altArrowLeft, 'Leave game', bg: C.paper, onTap: onLeave),
        ),
        Align(
          // Makes room for the timer on narrow phones.
          alignment: Alignment(MediaQuery.sizeOf(context).width < 370 ? -.36 : 0, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                m.bestOf == 1
                    ? 'One round'
                    : m.round > m.bestOf
                    ? 'Decider'
                    : 'Round ${m.round} of ${m.bestOf}',
                style: T.body(16, weight: 750),
              ),
              if (m.bestOf > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 1; i <= m.bestOf; i++)
                        AnimatedContainer(
                          duration: Ease.base,
                          curve: Ease.out,
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          width: i == m.round ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(color: i <= m.round ? C.ink : const Color(0x33000000), borderRadius: BorderRadius.circular(4)),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (m.endsAt != null && m.phase == Phase.play && !(m.kind == 'rps' && m.g?['show'] == true))
                Container(
                  decoration: const BoxDecoration(color: C.paper, shape: BoxShape.circle),
                  padding: const EdgeInsets.all(2),
                  child: Countdown(endsAt: m.endsAt!, span: m.span, size: 46),
                ),
              if (!solo) ...[const SizedBox(width: 8), ChatDot(room, bg: C.paper)],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Players with their score. Whoever is up stands taller.
class Seats extends StatelessWidget {
  const Seats(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;

  @override
  Widget build(BuildContext context) {
    final turn = m.phase == Phase.play ? (m.g?['turn'] as String?) : null;
    final won = m.phase == Phase.matchEnd ? m.champs : m.winners;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      decoration: BoxDecoration(color: const Color(0x4DFFFFFF), borderRadius: BorderRadius.circular(28)),
      child: Row(
        children: [
          for (final id in m.all)
            Expanded(
              child: Builder(
                builder: (_) {
                  final p = room.player(id), here = m.seats.contains(id) && (p?.online ?? false);
                  final mood = !here
                      ? Mood.sleep
                      : won == null
                      ? (turn == id ? Mood.think : Mood.idle)
                      : won.contains(id)
                      ? Mood.cheer
                      : won.isEmpty
                      ? Mood.idle
                      : Mood.sad;
                  final small = m.all.length > 4;
                  return Semantics(
                    label: '${nameOf(room, id)}, ${m.wins[id] ?? 0} rounds won${turn == id ? ', playing now' : ''}${here ? '' : ', away'}',
                    excludeSemantics: true,
                    child: AnimatedOpacity(
                      duration: Ease.base,
                      opacity: here ? 1 : .45,
                      child: AnimatedScale(
                        duration: Ease.base,
                        curve: Ease.out,
                        scale: turn == null
                            ? 1
                            : turn == id
                            ? 1.08
                            : .92,
                        child: Flex(
                          direction: m.all.length <= 2 ? Axis.horizontal : Axis.vertical,
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Buddy(p?.look ?? const [0, 0, 0, 0, 0, 0], size: small ? 36 : 50, mood: mood),
                            SizedBox(width: m.all.length <= 2 ? 8 : 0, height: 2),
                            Flexible(
                              fit: FlexFit.loose,
                              flex: m.all.length <= 2 ? 1 : 0,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: m.all.length <= 2 ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                                children: [
                                  Text(
                                    nameOf(room, id),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: T.body(small ? 12 : 15, weight: 700, height: 1.1),
                                  ),
                                  Text('${m.wins[id] ?? 0}', style: T.count(small ? 16 : 22, color: C.ink)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro(this.m, {super.key});
  final MatchView m;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      child: Column(
        children: [
          Rise(child: GameArt(m.kind, size: 170)),
          const SizedBox(height: 14),
          Rise(
            index: 2,
            child: Text(
              m.round == 1
                  ? infoOf(m.kind).name
                  : m.round > m.bestOf
                  ? 'Decider'
                  : 'Round ${m.round}',
              textAlign: TextAlign.center,
              style: T.display(44),
            ),
          ),
          const SizedBox(height: 6),
          Rise(index: 4, child: Text(m.round >= m.bestOf && m.bestOf > 1 ? 'This one settles it' : infoOf(m.kind).tagline, style: T.body(19, weight: 600))),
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
    final title = w.isEmpty
        ? 'Nobody takes it'
        : w.length > 1
        ? 'Shared round'
        : mine
        ? 'Your round'
        : '${nameOf(room, w.first)} takes it';
    return Stack(
      children: [
        if (mine) const Positioned.fill(child: Confetti()),
        Align(
          alignment: Alignment.bottomCenter,
          child: Rise(
            child: Container(
              margin: EdgeInsets.fromLTRB(12, 0, 12, 12 + MediaQuery.paddingOf(context).bottom),
              constraints: const BoxConstraints(maxWidth: 536),
              padding: const EdgeInsets.fromLTRB(16, 12, 22, 12),
              decoration: BoxDecoration(
                color: C.ink,
                borderRadius: BorderRadius.circular(34),
                boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 30, offset: Offset(0, 12))],
              ),
              child: Row(
                children: [
                  for (final id in w.take(3)) Buddy(room.player(id)?.look ?? const [0, 0, 0, 0, 0, 0], size: 66, mood: Mood.cheer),
                  if (w.isEmpty) Buddy(room.me.look, size: 66, mood: Mood.shock),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.display(23, color: C.paper),
                        ),
                        const SizedBox(height: 3),
                        Text(_sub(), style: T.body(16, color: const Color(0xFFBDBCC8))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _sub() => switch (m.kind) {
    'guess' => 'The number was ${m.g?['secret']}. Next round soon',
    _ => 'Next round in a moment',
  };
}

class _MatchEnd extends StatelessWidget {
  const _MatchEnd(this.m, this.room, {required this.solo, required this.onLeave});
  final MatchView m;
  final Room room;
  final bool solo;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final me = room.me.id, tie = m.champs.isEmpty, won = m.champs.contains(me);
    final hero = tie || won ? me : m.champs.first;
    final title = tie
        ? 'Dead even'
        : m.champs.length > 1
        ? 'Shared crown'
        : won
        ? 'You win'
        : '${nameOf(room, hero)} wins';
    final order = [...m.all]..sort((a, b) => (m.wins[b] ?? 0).compareTo(m.wins[a] ?? 0));
    final color = C.game(m.kind);
    return Positioned.fill(
      child: Material(
        color: color,
        child: Stack(
          children: [
            SafeArea(
              child: Fit(
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Column(
                            children: [
                              Rise(child: Buddy(room.player(hero)?.look ?? room.me.look, size: 190, mood: tie ? Mood.shock : Mood.cheer)),
                              const SizedBox(height: 12),
                              Rise(
                                index: 1,
                                child: FittedBox(child: Text(title, style: T.display(52))),
                              ),
                              const SizedBox(height: 4),
                              Rise(
                                index: 2,
                                child: Text(
                                  tie
                                      ? 'Nobody blinked.'
                                      : won
                                      ? 'Take a bow.'
                                      : 'Ask for a rematch.',
                                  style: T.body(19, weight: 600),
                                ),
                              ),
                              const SizedBox(height: 22),
                              Rise(
                                index: 3,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
                                  decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(30)),
                                  child: Column(
                                    children: [
                                      for (final id in order)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 6),
                                          child: Row(
                                            children: [
                                              Buddy(room.player(id)?.look ?? const [0, 0, 0, 0, 0, 0], size: 42, alive: false),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Text(nameOf(room, id), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(18, weight: 700)),
                                              ),
                                              if (m.champs.contains(id))
                                                const Padding(
                                                  padding: EdgeInsets.only(right: 10),
                                                  child: Icon(SolarIconsBold.crownMinimalistic, size: 22, color: C.genda),
                                                ),
                                              Text('${m.wins[id] ?? 0}', style: T.count(24)),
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
                      const SizedBox(height: 10),
                      Pill(solo ? 'Done' : 'Pick another game', color: C.paper, onTap: solo ? onLeave : h.endMatch),
                    ] else
                      SizedBox(
                        height: 60,
                        child: Center(child: Text('Waiting for the host', style: T.body(19, weight: 650))),
                      ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
            if (won) const Positioned.fill(child: Confetti()),
            if (!solo)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 10,
                right: 16,
                child: ChatDot(room, bg: C.paper),
              ),
          ],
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
