import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/level.dart';
import '../core/store.dart';
import '../games/game.dart';
import '../net/room.dart';
import 'art.dart';
import 'buddy.dart';
import 'chat.dart';
import 'game_screen.dart';
import 'kit.dart';
import 'theme.dart';

/// Numbers worked out from saved matches, newest first.
class Stats {
  Stats(this.played, this.won, this.tied, this.streak, this.best, this.byGame, this.rival, this.rivalGames);
  final int played, won, tied, streak, best, rivalGames;

  /// kind -> (played, won)
  final Map<String, (int, int)> byGame;

  /// Who you have faced most.
  final Player? rival;
  int get lost => played - won - tied;
  double get rate => played == 0 ? 0 : won / played;

  static Stats of(List<PastMatch> all, String me) {
    var won = 0, tied = 0, streak = 0, best = 0, run = 0, open = true;
    final games = <String, (int, int)>{}, faced = <String, (int, Player)>{};
    for (final m in all) {
      final w = m.champs.contains(me);
      if (w) {
        won++;
        best = max(best, ++run);
        if (open) streak++;
      } else {
        run = 0;
        open = false;
        if (m.champs.isEmpty && m.players.length > 1) tied++;
      }
      final (p, x) = games[m.kind] ?? (0, 0);
      games[m.kind] = (p + 1, x + (w ? 1 : 0));
      for (final p in m.players) {
        // CPUs get a new id every time, so they are counted by name.
        if (p.id != me) faced[p.isBot ? p.name : p.id] = ((faced[p.isBot ? p.name : p.id]?.$1 ?? 0) + 1, p);
      }
    }
    final top = faced.values.fold<(int, Player)?>(null, (a, b) => a == null || b.$1 > a.$1 ? b : a);
    return Stats(all.length, won, tied, streak, best, games, top?.$2, top?.$1 ?? 0);
  }
}

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  if (d.inDays < 7) return d.inDays == 1 ? 'Yesterday' : '${d.inDays} days ago';
  return '${t.day}/${t.month}/${t.year}';
}

class StatsTab extends StatefulWidget {
  const StatsTab({super.key});
  @override
  State<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<StatsTab> {
  late List<PastMatch> _all = store.history;

  Future<void> _clear() async {
    final yes = await confirm(
      context,
      'Clear everything?',
      'Removes all results, saved chats and shared files from this phone. This cannot be undone.',
      'Clear it all',
    );
    if (!yes) return;
    store.clearHistory();
    setState(() => _all = store.history);
  }

  @override
  Widget build(BuildContext context) {
    final me = store.profile!, s = Stats.of(_all, me.id);
    if (_all.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Buddy(me.look, size: 170, mood: Mood.sleep, disc: false),
            const SizedBox(height: 14),
            Text('No games yet', style: T.display(27)),
            const SizedBox(height: 4),
            Text('Play one and your story starts here.', style: T.body(16, color: C.dim)),
            const SizedBox(height: 90),
          ],
        ),
      );
    }
    return Fit(
      pad: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView.builder(
        padding: EdgeInsets.only(top: 8, bottom: 100 + MediaQuery.paddingOf(context).bottom),
        itemCount: _all.length + 1,
        itemBuilder: (_, i) => i == 0 ? _top(me, s) : Padding(padding: const EdgeInsets.only(bottom: 8), child: _Row(_all[i - 1], me.id)),
      ),
    );
  }

  Widget _top(Player me, Stats s) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Level ${Level.of(store.score)}', style: T.display(28)),
                Text('${Level.title(Level.of(store.score))}, ${store.score} points', style: T.body(15, color: C.dim)),
              ],
            ),
          ),
          Dot(SolarIconsOutline.trashBinMinimalistic, 'Clear history', onTap: _clear),
        ],
      ),
      const SizedBox(height: 10),
      LevelBar(store.score),
      const SizedBox(height: 12),
      Glass(
        radius: 32,
        glow: lookColor(me.look),
        pad: const EdgeInsets.fromLTRB(18, 14, 8, 0),
        child: Row(
          children: [
            Semantics(
              label: '${(s.rate * 100).round()} percent won',
              excludeSemantics: true,
              child: SizedBox.square(
                dimension: 116,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: s.rate),
                  duration: Calm.on.value ? Duration.zero : const Duration(milliseconds: 900),
                  curve: Ease.out,
                  builder: (_, v, _) => CustomPaint(
                    painter: _Arc(v, C.ink, const Color(0x1A15141B)),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${(v * 100).round()}%', style: T.count(31)),
                          Text('won', style: T.body(14, color: C.dim)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.bottomRight,
                child: Buddy(me.look, size: 152, disc: false, mood: s.streak > 1 ? Mood.cheer : Mood.idle),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          for (final (i, (n, l)) in [(s.played, 'Played'), (s.won, 'Won'), (s.lost, 'Lost'), (s.tied, 'Tied')].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Glass(
                radius: 22,
                pad: const EdgeInsets.symmetric(vertical: 13),
                child: Column(
                  children: [
                    Text('$n', style: T.count(25)),
                    const SizedBox(height: 2),
                    Text(l, style: T.body(14, color: C.dim)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _Fact(
              '${s.best}',
              s.best == 1 ? 'win in a row, your best' : 'wins in a row, your best',
              Icon(SolarIconsBold.fire, size: 30, color: C.coral),
            ),
          ),
          const SizedBox(width: 8),
          if (s.rival != null) Expanded(child: _Fact('${s.rivalGames}x', 'against ${s.rival!.name}', Buddy(s.rival!.look, size: 44, alive: false))),
        ],
      ),
      const SizedBox(height: 8),
      Glass(
        radius: 26,
        pad: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          children: [
            for (final g in games)
              if (s.byGame[g.kind] case (final p, final w)?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      GameArt(g.kind, size: 34),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(15, weight: 620)),
                                ),
                                Text('$w of $p', style: T.body(14, color: C.dim)),
                              ],
                            ),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(value: w / p, minHeight: 7, color: C.game(g.kind), backgroundColor: const Color(0x1415141B)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
        child: Text('Past games', style: T.display(22)),
      ),
    ],
  );
}

class _Fact extends StatelessWidget {
  const _Fact(this.big, this.small, this.art);
  final String big, small;
  final Widget art;
  @override
  Widget build(BuildContext context) => Glass(
    radius: 24,
    pad: const EdgeInsets.fromLTRB(16, 12, 12, 12),
    child: SizedBox(
      height: 62,
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(big, style: T.count(24)),
                Text(
                  small,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: T.body(13.5, color: C.dim, height: 1.15),
                ),
              ],
            ),
          ),
          art,
        ],
      ),
    ),
  );
}

class _Arc extends CustomPainter {
  _Arc(this.v, this.color, this.track);
  final double v;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    const w = 11.0;
    final r = (Offset.zero & size).deflate(w / 2), p = BuddyPainter.line(w, track);
    canvas.drawArc(r, 0, 2 * pi, false, p);
    if (v > 0) canvas.drawArc(r, -pi / 2, 2 * pi * v, false, p..color = color);
  }

  @override
  bool shouldRepaint(_Arc o) => o.v != v;
}

class _Row extends StatelessWidget {
  const _Row(this.m, this.me);
  final PastMatch m;
  final String me;

  @override
  Widget build(BuildContext context) {
    final won = m.champs.contains(me), tie = m.champs.isEmpty, chat = store.hasLog(m.log);
    final scores = [
      for (final (i, p) in m.players.indexed)
        if (i < 3) '${p.id == me ? 'You' : p.name} ${m.wins[i]}',
    ].join(', ');
    return Tap(
      onTap: chat ? () => Navigator.push(context, screen<void>(OldChat(m.log))) : null,
      child: Glass(
        radius: 24,
        pad: const EdgeInsets.fromLTRB(10, 9, 14, 9),
        child: Row(
          children: [
            if (isGame(m.kind))
              GameArt(m.kind, size: 48)
            else
              const SizedBox.square(dimension: 48, child: Icon(SolarIconsBold.gamepad, size: 30, color: C.dim)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nameOfGame(m.kind), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(16, weight: 650)),
                  Text(
                    m.players.length > 3 ? '$scores and ${m.players.length - 3} more' : scores,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(14, color: C.dim),
                  ),
                  Text(chat ? '${ago(m.at)}, tap for chat' : ago(m.at), style: T.body(13, color: C.dim)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(color: won ? C.ink : C.paper, borderRadius: BorderRadius.circular(16)),
              child: Text(
                m.players.length == 1
                    ? 'Solo'
                    : tie
                    ? 'Tie'
                    : (won ? 'Won' : 'Lost'),
                style: T.body(14, weight: 650, color: won ? C.paper : C.ink, height: 1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
