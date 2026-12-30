import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../net/lobby.dart';
import '../net/room.dart';
import 'buddy.dart';
import 'kit.dart';
import 'rooms.dart';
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
                  text: shown ? 'Anyone with Toli sees you as ${store.profile!.name} ${markOf(store.guise.no)}' : 'Nobody sees you, and you see nobody',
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
              for (final near in all) _Row(near, () => onPlay(near)),
            ],
          );
        },
      ),
    );
  }
}

/// One of them. While their phone rings it says how that goes, instead of a button.
class _Row extends StatelessWidget {
  const _Row(this.near, this.onAsk);
  final Near near;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ringing,
    builder: (_, calls, _) {
      final (:who, :busy, half: _) = near;
      final call = calls[who.no];
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Glass(
          radius: 26,
          pad: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              Buddy(who.look, size: 48, alive: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${who.name} ${markOf(who.no!)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(16.5, weight: 680, height: 1.2)),
                    Text(call?.text ?? (busy ? 'In a room' : 'Free to play'), style: T.body(14.5, color: busy || call != null ? C.dim : C.green, height: 1.2)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (call?.on ?? false)
                const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3, color: C.ink))
              else if (!busy)
                Pill(call == null ? 'Play' : 'Again', small: true, wide: false, onTap: onAsk),
            ],
          ),
        ),
      );
    },
  );
}

/// The same people, from inside a room: ask one after the other, at any time.
Future<void> showOnline(BuildContext context, Room room) async {
  // A room for friends, so a stranger coming in is a decision.
  if (!room.passing &&
      !await confirm(
        context,
        'Let people from Online in?',
        'Whoever you ask gets the code of this room, its chat and your tag. For a fresh room, start from the Online page.',
        'Go on',
        color: C.green,
      )) {
    return;
  }
  if (!context.mounted) return;
  await sheet<void>(
    context,
    (_) => ValueListenableBuilder(
      valueListenable: Reach.online,
      builder: (_, state, _) {
        final (all, up) = state;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Ask from Online', style: T.display(28)),
            Text(
              !store.flag('seen')
                  ? 'You are hidden. Turn on Show me here on the Online page first.'
                  : !up
                  ? 'Connecting'
                  : all.isEmpty
                  ? 'Nobody else has Toli open right now'
                  : 'Ask as many as you like. Each says yes or no.',
              style: T.body(16, color: C.dim),
            ),
            const SizedBox(height: 14),
            for (final near in all) _Row(near, () => callFriend(room, near.who, half: near.half)),
          ],
        );
      },
    ),
  );
}
