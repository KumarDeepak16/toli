import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../net/lobby.dart';
import 'buddy.dart';
import 'kit.dart';
import 'settings.dart';
import 'theme.dart';

/// Everyone who has Toli open right now, wherever they are. One tap asks them to play.
class OnlineTab extends StatelessWidget {
  const OnlineTab({super.key, required this.onPlay, required this.onChanged});
  final void Function(Near) onPlay;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final shown = store.flag('seen');
    return Fit(
      pad: EdgeInsets.zero,
      child: ValueListenableBuilder(
        valueListenable: Reach.online,
        builder: (_, state, _) {
          final (all, up) = state;
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 100 + MediaQuery.paddingOf(context).bottom),
            children: [
              Text('Online now', style: T.display(30)),
              Text(
                !shown
                    ? 'You are hidden, so you see nobody either'
                    : !up
                    ? 'Connecting'
                    : switch (all.length) {
                        0 => 'Only this phone right now',
                        1 => '1 other phone has Toli open',
                        final n => '$n other phones have Toli open',
                      },
                style: T.body(16, color: C.dim),
              ),
              const SizedBox(height: 14),
              Glass(
                radius: 28,
                pad: const EdgeInsets.fromLTRB(14, 4, 16, 4),
                child: SettingRow(
                  icon: SolarIconsBold.global,
                  color: C.green,
                  title: 'Show me here',
                  text: 'Anyone with Toli sees your name and player',
                  end: Toggle(shown, label: 'Show me here', (v) {
                    store.setFlag('seen', v);
                    Reach.tune();
                    onChanged();
                  }),
                ),
              ),
              const SizedBox(height: 12),
              if (shown && !up)
                const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 3.4, color: C.ink)),
                )
              else if (shown && all.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 26),
                  child: Column(
                    children: [
                      Buddy(store.profile!.look, size: 150, disc: false, mood: Mood.think),
                      const SizedBox(height: 10),
                      Text('Nobody else yet', style: T.display(22)),
                      Text(
                        'Whoever opens Toli shows up here by itself.',
                        textAlign: TextAlign.center,
                        style: T.body(15.5, color: C.dim),
                      ),
                    ],
                  ),
                ),
              for (final near in all)
                Padding(
                  key: ValueKey(near.who.no),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Glass(
                    radius: 26,
                    pad: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Row(
                      children: [
                        Buddy(near.who.look, size: 48, alive: false),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(near.who.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(16.5, weight: 680, height: 1.2)),
                              Text(near.busy ? 'In a room' : 'Free to play', style: T.body(14.5, color: near.busy ? C.dim : C.green, height: 1.2)),
                            ],
                          ),
                        ),
                        if (!near.busy) Pill('Play', small: true, wide: false, onTap: () => onPlay(near)),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
