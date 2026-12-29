import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/level.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'home.dart';
import 'kit.dart';
import 'theme.dart';

/// Tap anyone to see who they are: a person with how much they play and win, or a bot.
Future<void> showPlayer(BuildContext context, Player p) {
  final bot = p.isBot, level = Level.of(p.score), lost = p.played - p.won - p.tied;
  String part(int n) => p.played == 0 ? '-' : '${(n * 100 / p.played).round()}%';
  return sheet<void>(
    context,
    (_) => Column(
      children: [
        Buddy(p.look, size: 150, mood: Mood.happy),
        const SizedBox(height: 10),
        Text(p.name, style: T.display(30)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 5, 14, 5),
          decoration: BoxDecoration(color: bot ? C.ink : C.tint(lookColor(p.look), .75), borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 7,
            children: [
              Icon(bot ? SolarIconsBold.cpuBolt : SolarIconsBold.star, size: 17, color: bot ? C.sun : C.ink),
              Text(
                bot ? 'AI bot, ${const ['easy', 'medium', 'hard'][p.level!.clamp(0, 2)]}' : '${Level.title(level)}, level $level',
                style: T.body(15, weight: 680, color: bot ? C.paper : C.ink),
              ),
            ],
          ),
        ),
        if (bot) ...[
          const SizedBox(height: 12),
          Text(
            rivals[p.level!.clamp(0, 2)].line.split('. ').skip(1).join('. '),
            textAlign: TextAlign.center,
            style: T.body(17, color: C.dim),
          ),
        ] else ...[
          const SizedBox(height: 18),
          Row(
            spacing: 8,
            children: [
              for (final (n, l, color) in [
                ('${p.played}', 'Games', C.ink),
                (part(p.won), 'Won', const Color(0xFF13834F)),
                (part(lost < 0 ? 0 : lost), 'Lost', C.coral),
              ])
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(color: C.mist, borderRadius: BorderRadius.circular(20)),
                    child: Column(
                      children: [
                        FittedBox(
                          child: Text(n, style: T.count(27, color: color)),
                        ),
                        const SizedBox(height: 2),
                        Text(l, style: T.body(13.5, color: C.dim)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
      ],
    ),
  );
}
