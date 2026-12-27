import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../games/game.dart';
import 'art.dart';
import 'kit.dart';
import 'theme.dart';

const _rules = {
  'doodle': [
    'One player picks a word.',
    'Everybody draws it before the timer runs out.',
    'All drawings show up together. The room votes, the best one takes the round.',
  ],
  'bingo': [
    'Shuffle your card of 1 to 25, or swap numbers, then lock it.',
    'Take turns calling a number. It gets crossed on every card.',
    'Finish five lines, across, down or diagonal. Bingo!',
  ],
  'ttt': ['Two players. One is X, one is O.', 'Take turns to claim a square.', 'Three in a row takes the round.'],
  'rps': [
    'Pick stone, paper or scissors before time runs out.',
    'Stone breaks scissors, scissors cut paper, paper wraps stone.',
    'With more players, losing hands drop out until one is left.',
  ],
  'guess': [
    'The host phone hides a secret number.',
    'Take turns. After each guess you hear higher or lower.',
    'The range keeps shrinking. Hit the number to win.',
  ],
};

/// Three short steps, and a voice that reads them out.
Future<void> showRules(BuildContext context, String kind) => sheet<void>(context, (_) => _Rules(kind)).whenComplete(Sound.hush);

class _Rules extends StatefulWidget {
  const _Rules(this.kind);
  final String kind;
  @override
  State<_Rules> createState() => _RulesState();
}

class _RulesState extends State<_Rules> {
  bool _talking = false;

  Future<void> _listen() async {
    if (_talking) return Sound.hush();
    setState(() => _talking = true);
    await Sound.tell('rules_${widget.kind}');
    if (mounted) setState(() => _talking = false);
  }

  @override
  Widget build(BuildContext context) {
    final g = infoOf(widget.kind), color = C.game(widget.kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('How to play', style: T.body(15, color: C.dim)),
                  Text(g.name, style: T.display(28)),
                ],
              ),
            ),
            GameArt(widget.kind, size: 84),
          ],
        ),
        const SizedBox(height: 12),
        for (final (i, r) in _rules[widget.kind]!.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: C.tint(color, .72), shape: BoxShape.circle),
                  child: Text('${i + 1}', style: T.count(18)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(r, style: T.body(17, height: 1.35)),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        Pill(_talking ? 'Stop' : 'Read it to me', icon: _talking ? SolarIconsBold.stopCircle : SolarIconsBold.volumeLoud, onTap: _listen),
      ],
    );
  }
}
