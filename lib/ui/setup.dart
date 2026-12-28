import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../games/game.dart';
import '../net/room.dart';
import 'art.dart';
import 'buddy.dart';
import 'home.dart';
import 'kit.dart';
import 'rules.dart';
import 'theme.dart';

class Setup {
  const Setup(this.bestOf, this.opts, this.rivals, this.seats);
  final int bestOf;

  /// CPUs to play against alone, as places in [rivals].
  final Set<int> rivals;
  final Json opts;
  final List<String> seats;
}

/// Rounds, options and who plays. Remembers the last choice per game.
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

/// Told instead of the setup when a game needs people and only the CPU is here.
Future<void> needLive(BuildContext context, GameInfo g, String button, VoidCallback onTap) => sheet<void>(
  context,
  (c) => Column(
    children: [
      GameArt(g.kind, size: 150),
      const SizedBox(height: 10),
      Text('Live players only', style: T.display(26)),
      const SizedBox(height: 4),
      Text(
        'A CPU cannot sing. Play ${g.name} with a friend, each on your own phone.',
        textAlign: TextAlign.center,
        style: T.body(16, color: C.dim),
      ),
      const SizedBox(height: 18),
      Pill(
        button,
        icon: SolarIconsBold.userPlus,
        onTap: () {
          Navigator.pop(c);
          onTap();
        },
      ),
      const SizedBox(height: 8),
      Pill('Rules', color: C.paper, icon: SolarIconsOutline.questionCircle, onTap: () => showRules(c, g.kind)),
    ],
  ),
);

class _SetupSheetState extends State<SetupSheet> {
  static const _best = [1, 3, 5, 7];
  late final _was = _last[widget.game.kind];
  late int _bestOf = _was?.bestOf ?? (const ['ludo', 'hexgl'].contains(widget.game.kind) ? 1 : 3);

  /// Ludo is best with a full board. The rest start with one.
  late final Set<int> _rivals = {
    ...?_was?.rivals,
    if (_was == null) ...(widget.game.kind == 'ludo' ? const [0, 1, 2] : const [1]),
  };

  void _rival(int i) => setState(() {
    if (widget.game.max == 2) _rivals.clear();
    // At least one stays.
    if (!_rivals.remove(i) || _rivals.isEmpty) _rivals.add(i);
  });

  void _addCpu() {
    final p = widget.onCpu!();
    if (p == null) return toast('The room is full', color: C.coral);
    setState(() {
      _here.add(p);
      if (_seats.length < widget.game.max) _seats.add(p.id);
    });
  }

  late final Json _opts = {for (final e in widget.game.options.entries) e.key: _was?.opts[e.key] ?? e.value.$2.first};
  late final List<Player> _here = [
    for (final p in widget.players)
      if (p.online && !(widget.game.live && p.isBot)) p,
  ];
  late final Set<String> _seats = {for (final p in _here.take(widget.game.max)) p.id};

  void _seat(String id) {
    setState(() {
      if (_seats.remove(id)) return;
      // A full table swaps out the oldest pick instead of refusing.
      if (_seats.length >= widget.game.max) _seats.remove(_seats.last);
      _seats.add(id);
    });
  }

  void _go() {
    final s = Setup(
      _bestOf,
      _opts,
      {..._rivals},
      [
        for (final p in _here)
          if (_seats.contains(p.id)) p.id,
      ],
    );
    _last[widget.game.kind] = s;
    Navigator.pop(context, s);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Text(t, style: T.body(16, weight: 700)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.name, style: T.display(27)),
                  const SizedBox(height: 4),
                  Text(g.live ? '${g.tagline}. Live players only' : g.tagline, style: T.body(15, color: C.dim)),
                  const SizedBox(height: 8),
                  Pill('Rules', icon: SolarIconsOutline.questionCircle, small: true, wide: false, color: C.paper, onTap: () => showRules(context, g.kind)),
                ],
              ),
            ),
            GameArt(g.kind, size: 92),
          ],
        ),
        if (widget.solo) ...[
          label(g.max == 2 ? 'Against' : 'Against, pick one or more'),
          Row(
            children: [
              for (final (i, r) in rivals.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    selected: _rivals.contains(i),
                    child: Tap(
                      onTap: () => _rival(i),
                      child: AnimatedContainer(
                        duration: Ease.fast,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: _rivals.contains(i) ? C.tint(lookColor(r.look), .72) : C.mist,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(width: 2.5, color: _rivals.contains(i) ? C.ink : Colors.transparent),
                        ),
                        child: Column(
                          children: [
                            Buddy(r.look, size: 64, mood: _rivals.contains(i) ? Mood.happy : Mood.idle),
                            const SizedBox(height: 6),
                            FittedBox(child: Text(r.name, style: T.body(15, weight: 650))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _rivals.length == 1 ? rivals[_rivals.first].line : '${_rivals.length + 1} players: you and ${_rivals.length} CPUs',
            style: T.body(16, color: C.dim),
          ),
        ] else if (_here.length > 2 || g.max > 2 && !g.live && widget.onCpu != null) ...[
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
              if (widget.onCpu != null && !g.live)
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
        label('Best of'),
        Choice([for (final b in _best) '$b'], _best.indexOf(_bestOf), (i) => setState(() => _bestOf = _best[i])),
        for (final e in g.options.entries) ...[
          label(e.value.$1),
          Choice(e.value.$3, e.value.$2.indexOf(_opts[e.key] as int), (i) => setState(() => _opts[e.key] = e.value.$2[i])),
        ],
        const SizedBox(height: 26),
        Pill(_seats.length < 2 && !widget.solo ? 'Pick at least 2' : 'Start', onTap: _seats.length < 2 && !widget.solo ? null : _go),
      ],
    );
  }
}
