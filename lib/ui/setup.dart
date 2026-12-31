import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../games/game.dart';
import '../net/room.dart';
import 'art.dart';
import 'buddy.dart';
import 'kit.dart';
import 'rules.dart';
import 'theme.dart';

class Setup {
  const Setup(this.bestOf, this.opts, this.cpus, this.level, this.seats);
  final int bestOf;

  /// How many CPUs to play against alone, and how strong they are.
  final int cpus, level;
  final Json opts;
  final List<String> seats;
}

/// Only what this game needs, with a good answer already picked. Remembers the last choice.
class SetupSheet extends StatefulWidget {
  const SetupSheet(this.game, {super.key, this.solo = false, this.players = const [], this.me = '', this.onCpu});
  final GameInfo game;
  final bool solo;
  final List<Player> players;
  final String me;

  /// Brings one more CPU into the room. Null when it is full.
  final Player? Function()? onCpu;
  @override
  State<SetupSheet> createState() => _SetupSheetState();
}

final _last = <String, Setup>{};

class _SetupSheetState extends State<SetupSheet> {
  GameInfo get g => widget.game;
  late final _was = _last[g.kind];
  late int _bestOf = _was?.bestOf ?? g.best, _level = _was?.level ?? 1;

  /// Ludo is best with a full board, and some games are fun alone. The rest start with one rival.
  late int _cpus = _was?.cpus ?? (g.kind == 'ludo' ? 3 : (g.solo ? 0 : 1));
  late final _counts = [
    if (g.solo) 0,
    if (g.cpu)
      for (var i = 1; i < min(g.max, 4); i++) i,
  ];
  bool get _more => g.cpu && widget.onCpu != null;

  void _addCpu() {
    final p = widget.onCpu!();
    if (p == null) return toast('The room is full', color: C.coral);
    setState(() {
      _here.add(p);
      if (_seats.length < g.max) _seats.add(p.id);
    });
  }

  late final Json _opts = {for (final e in g.options.entries) e.key: _was?.opts[e.key] ?? e.value.$2.first};
  late final List<Player> _here = [
    for (final p in widget.players)
      if (p.online && (g.cpu || !p.isBot)) p,
  ];
  late final Set<String> _seats = {for (final p in _here.take(g.max)) p.id};

  void _seat(String id) {
    setState(() {
      if (_seats.remove(id)) return;
      // A full table swaps out the oldest pick instead of refusing.
      if (_seats.length >= g.max) _seats.remove(_seats.last);
      _seats.add(id);
    });
  }

  /// Sharbat alone goes on where it was left, so there is no level to pick.
  bool get _endless => g.kind == 'sort' && (widget.solo ? _cpus == 0 : _seats.length == 1);

  void _go() {
    final s = Setup(
      _bestOf,
      {..._opts, if (_endless) 'up': store.best('sharbat') ?? 0},
      _cpus,
      _level,
      [
        for (final p in _here)
          if (_seats.contains(p.id)) p.id,
      ],
    );
    _last[g.kind] = s;
    Navigator.pop(context, s);
  }

  @override
  Widget build(BuildContext context) {
    final few = !widget.solo && _seats.length < (g.solo ? 1 : 2);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(t, style: T.body(15, weight: 700)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            GameArt(g.kind, size: 68),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(g.name, maxLines: 1, style: T.display(27)),
                  ),
                  Text(g.tagline, style: T.body(15, color: C.dim)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Pill('Rules', icon: SolarIconsOutline.questionCircle, small: true, wide: false, color: C.paper, onTap: () => showRules(context, g.kind)),
          ],
        ),
        if (widget.solo) ...[
          if (_counts.length > 1) ...[
            label('Players'),
            Choice([for (final n in _counts) n == 0 ? 'Just me' : '${n + 1}'], _counts.indexOf(_cpus), (i) => setState(() => _cpus = _counts[i])),
          ],
          // Snakes and ladders is all luck.
          if (_cpus > 0 && g.kind != 'snakes') ...[
            label('CPU'),
            Choice(const ['Easy', 'Medium', 'Hard'], _level, (i) => setState(() => _level = i)),
          ],
        ] else if (_here.length > 2 || g.max > 2 && _more) ...[
          label(g.max == 2 ? 'Pick two. The rest watch.' : 'Who plays'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in _here)
                Semantics(
                  selected: _seats.contains(p.id),
                  child: Tap(
                    onTap: () => _seat(p.id),
                    child: AnimatedContainer(
                      duration: Ease.fast,
                      padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                      decoration: BoxDecoration(color: _seats.contains(p.id) ? C.ink : C.mist, borderRadius: BorderRadius.circular(30)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Buddy(p.look, size: 36, alive: false),
                          const SizedBox(width: 8),
                          Text(p.name, style: T.body(16, weight: 650, color: _seats.contains(p.id) ? C.paper : C.ink)),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_more)
                Tap(
                  onTap: _addCpu,
                  label: 'Add a CPU player',
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(width: 2, color: C.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(SolarIconsOutline.addCircle, size: 21),
                        const SizedBox(width: 8),
                        Text('CPU', style: T.body(16, weight: 650)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (g.rounds.length > 1) ...[
          label('Best of'),
          Choice([for (final b in g.rounds) '$b'], g.rounds.indexOf(_bestOf), (i) => setState(() => _bestOf = g.rounds[i])),
        ],
        for (final e in _endless ? const <MapEntry<String, (String, List<int>, List<String>)>>[] : g.options.entries) ...[
          label(e.value.$1),
          Choice(e.value.$3, e.value.$2.indexOf(_opts[e.key] as int), (i) => setState(() => _opts[e.key] = e.value.$2[i])),
        ],
        const SizedBox(height: 22),
        Pill(few ? 'Pick at least 2' : 'Start', onTap: few ? null : _go),
      ],
    );
  }
}
