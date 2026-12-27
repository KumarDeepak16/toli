import 'package:material_ui/material_ui.dart';

import '../core/level.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'home.dart';
import 'kit.dart';
import 'theme.dart';

/// Tap anyone to see who they are: name, level, and how often they win.
Future<void> showPlayer(BuildContext context, Player p, {bool me = false}) {
  final cpu = p.isBot ? rivals[p.level!.clamp(0, 2)] : null, level = Level.of(p.score);
  return sheet<void>(
    context,
    (_) => Column(
      children: [
        Buddy(p.look, size: 170, mood: Mood.happy),
        const SizedBox(height: 10),
        Text(p.name, style: T.display(30)),
        Text(
          cpu?.line ?? '${Level.title(level)}, level $level',
          textAlign: TextAlign.center,
          style: T.body(16, color: C.dim),
        ),
        if (cpu == null) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              for (final (i, (n, l)) in [(p.won, 'Matches won'), (p.played, 'Played'), (p.score, 'Score')].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(color: C.mist, borderRadius: BorderRadius.circular(20)),
                    child: Column(
                      children: [
                        FittedBox(child: Text('$n', style: T.count(27))),
                        const SizedBox(height: 2),
                        Text(l, style: T.body(13.5, color: C.dim)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    ),
  );
}
