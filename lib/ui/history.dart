import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../core/app.dart';
import '../core/store.dart';
import '../games/game.dart';
import 'art.dart';
import 'buddy.dart';
import 'chat.dart';
import 'kit.dart';
import 'theme.dart';

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  if (d.inDays < 7) return d.inDays == 1 ? 'Yesterday' : '${d.inDays} days ago';
  return '${t.day}/${t.month}/${t.year}';
}

/// Title bar shared by the quiet screens.
class Bar extends StatelessWidget {
  const Bar(this.title, {super.key, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
    child: Row(
      children: [
        Dot(SolarIconsOutline.altArrowLeft, 'Back', onTap: () => Navigator.pop(context)),
        const SizedBox(width: 14),
        Expanded(child: Text(title, style: T.display(24))),
        ?action,
      ],
    ),
  );
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late List<PastMatch> _all = store.history;

  @override
  Widget build(BuildContext context) {
    final me = store.profile?.id;
    final won = _all.where((m) => m.champs.contains(me)).length;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Bar(
              'Past games',
              action: _all.isEmpty
                  ? null
                  : Dot(
                      SolarIconsOutline.trashBinMinimalistic,
                      'Clear history',
                      onTap: () async {
                        if (!await confirm(
                          context,
                          'Clear everything?',
                          'Removes all results, saved chats and shared files from this phone. This cannot be undone.',
                          'Clear it all',
                        ))
                          return;
                        store.clearHistory();
                        setState(() => _all = store.history);
                      },
                    ),
            ),
            Expanded(
              child: _all.isEmpty
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Buddy(store.profile?.look ?? randomLook(), size: 150, mood: Mood.sleep),
                        const SizedBox(height: 20),
                        Text('Nothing here yet', style: T.display(26)),
                        const SizedBox(height: 6),
                        Text('Play one and it shows up.', style: T.body(17, color: C.dim)),
                        const SizedBox(height: 80),
                      ],
                    )
                  : Fit(
                      pad: const EdgeInsets.symmetric(horizontal: 16),
                      child: ListView.builder(
                        padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
                        itemCount: _all.length + 1,
                        itemBuilder: (_, i) => i == 0 ? _score(won) : _row(_all[i - 1], me),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _score(int won) => Container(
    margin: const EdgeInsets.only(bottom: 14, top: 4),
    padding: const EdgeInsets.fromLTRB(22, 18, 14, 0),
    decoration: BoxDecoration(color: C.tint(C.tota, .66), borderRadius: BorderRadius.circular(30)),
    child: Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$won', style: T.count(58)),
                Text(won == 1 ? 'win from ${_all.length} played' : 'wins from ${_all.length} played', style: T.body(17, weight: 600)),
              ],
            ),
          ),
        ),
        Buddy(store.profile!.look, size: 112, mood: won == 0 ? Mood.think : Mood.cheer),
      ],
    ),
  );

  Widget _row(PastMatch m, String? me) {
    final won = m.champs.contains(me), tie = m.champs.isEmpty;
    final chat = store.hasLog(m.log);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Tap(
        onTap: chat ? () => Navigator.push(context, screen<void>(OldChat(m.log))) : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: C.mist, borderRadius: BorderRadius.circular(26)),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(color: C.tint(C.game(m.kind), .66), borderRadius: BorderRadius.circular(18)),
                child: GameArt(m.kind, size: 44),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(infoOf(m.kind).name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(17, weight: 700)),
                    const SizedBox(height: 2),
                    Text(
                      [
                            for (final (i, p) in m.players.indexed)
                              if (i < 3) '${p.id == me ? 'You' : p.name} ${m.wins[i]}',
                          ].join(', ') +
                          (m.players.length > 3 ? ' and ${m.players.length - 3} more' : ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.body(15, color: C.dim),
                    ),
                    Text(ago(m.at) + (chat ? ', with chat' : ''), style: T.body(14, color: C.dim)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(color: won ? C.ink : C.paper, borderRadius: BorderRadius.circular(16)),
                child: Text(
                  tie
                      ? 'Tie'
                      : won
                      ? 'Won'
                      : 'Lost',
                  style: T.body(14, weight: 700, color: won ? C.paper : C.ink, height: 1),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
