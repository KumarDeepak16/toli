import 'package:material_ui/material_ui.dart';

import '../games/game.dart';
import 'art.dart';
import 'kit.dart';
import 'theme.dart';

const _rules = {
  'ludo': [
    'Roll a six to bring a piece out. A six, a hit or a piece home earns another roll. Three sixes in a row lose the turn.',
    'Land on a rival to send them back to their yard. Stars and coloured starts are safe.',
    'Go all the way around and up your lane. Home needs the exact number. First with every piece home wins.',
  ],
  'ulta': [
    'For live players only, no CPU. Everyone records a song, hears it in reverse and sends that. The original never leaves your phone.',
    'You get a friend\'s song in reverse. Tap Try and sing the same strange sound, then play yours in reverse: now it sounds like the song.',
    'Say which song it is, in 2 chances. The singer answers right or wrong, and right is 1 point. Meanwhile they guess yours.',
  ],
  'doodle': [
    'One player picks a word.',
    'Everybody draws it before the timer runs out.',
    'All drawings show up together. The room votes, the best one takes the round.',
  ],
  'tower': [
    'A floor swings on the hook. Tap to let it drop.',
    'Land it right on top for a golden floor. Golden floors in a row are worth more and more.',
    'Three misses and you are out. Most points when time is up wins.',
  ],
  '2048': [
    'Swipe to slide all tiles. Two of the same become one, worth double.',
    'Everybody gets the same tiles, against the clock.',
    'A full board with no move left ends your round. Most points win.',
  ],
  'hexgl': [
    'One lap, all from the same line. The ship drives by itself.',
    'Hold the left or right side to steer. Blue strips on the road give a boost.',
    'Walls cost speed, a fall costs seconds. First over the line wins.',
  ],
  'maze': [
    'One maze for everyone. The first at the star wins.',
    'Drag anywhere on the screen. Your player goes as far as your finger does, and stops when it stops.',
    'You leave a line behind you. Of the others you only see where they are, not the way they took.',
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
    'Everyone hides a secret number.',
    "Take turns to guess the next player's number. You hear higher or lower.",
    'The first to crack it wins the round.',
  ],
};

/// Three short steps.
Future<void> showRules(BuildContext context, String kind) => sheet<void>(context, (_) => _Rules(kind));

class _Rules extends StatelessWidget {
  const _Rules(this.kind);
  final String kind;

  @override
  Widget build(BuildContext context) {
    final g = infoOf(kind), color = C.game(kind);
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
            GameArt(kind, size: 84),
          ],
        ),
        const SizedBox(height: 12),
        for (final (i, r) in _rules[kind]!.indexed)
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
      ],
    );
  }
}
