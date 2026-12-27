import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/doodle.dart';
import '../../games/game.dart';
import '../../net/room.dart';
import '../buddy.dart';
import '../game_screen.dart';
import '../ink.dart';
import '../kit.dart';
import '../theme.dart';

class DoodleView extends StatefulWidget {
  const DoodleView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;
  @override
  State<DoodleView> createState() => _DoodleViewState();
}

class _DoodleViewState extends State<DoodleView> {
  late final Drawing _ink = Drawing(
    onStroke: (s) => widget.room.act({'s': s}),
    onUndo: () => widget.room.act({'undo': true}),
    onClear: () => widget.room.act({'clear': true}),
  );
  final _word = TextEditingController();
  Timer? _open;

  @override
  void initState() {
    super.initState();
    // Coming back after a drop: the host still has what was drawn.
    final saved = widget.room.art[widget.m.artKey(widget.room.me.id)];
    if (saved != null) _ink.load(saved);
    _arm();
  }

  @override
  void didUpdateWidget(DoodleView old) {
    super.didUpdateWidget(old);
    _arm();
  }

  /// Rebuilds once when the "get ready" moment is over.
  void _arm() {
    _open?.cancel();
    final wait = _untilOpen;
    if (wait > 0) _open = Timer(Duration(milliseconds: wait), () => mounted ? setState(() {}) : null);
  }

  int get _untilOpen {
    final m = widget.m;
    if (m.g!['step'] != 'draw' || m.endsAt == null || m.span.inMilliseconds < (m.g!['secs'] as int) * 1000) return 0;
    return m.endsAt!.difference(DateTime.now()).inMilliseconds - (m.g!['secs'] as int) * 1000;
  }

  @override
  void dispose() {
    _open?.cancel();
    _word.dispose();
    _ink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.m.g!['step'];
    return AnimatedSwitcher(
      duration: Ease.base,
      switchInCurve: Ease.out,
      child: switch (step) {
        'pick' => _pick(),
        'draw' || 'collect' =>
          widget.m.seats.contains(widget.room.me.id)
              ? _canvas(step == 'draw')
              : const Center(child: Status('They are drawing', sub: 'You see it all in a moment')),
        _ => _Gallery(widget.m, widget.room, key: const ValueKey('gallery')),
      },
    );
  }

  void _choose(String w) {
    final t = w.trim();
    if (t.isEmpty) return nope('Type a word first');
    FocusScope.of(context).unfocus();
    widget.room.act({'word': t});
  }

  Widget _pick() {
    final g = widget.m.g!, ideas = (g['ideas'] as List?)?.cast<String>();
    if (ideas == null) {
      final p = widget.room.player(g['picker'] as String);
      return Center(
        key: const ValueKey('wait'),
        child: SingleChildScrollView(
          child: Column(
            children: [
              Buddy(p?.look ?? const [0, 0, 0, 0, 0, 0], size: 170, mood: Mood.think),
              const SizedBox(height: 18),
              Status('${p?.name ?? 'Someone'} is picking', sub: 'Get your drawing finger ready'),
            ],
          ),
        ),
      );
    }
    return Center(
      key: const ValueKey('pick'),
      child: SingleChildScrollView(
        child: Column(
          children: [
            const Status('You pick the word', sub: 'Everybody draws it'),
            const SizedBox(height: 20),
            for (final (i, w) in ideas.indexed)
              Rise(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Pill(w, color: C.paper, onTap: () => _choose(w)),
                ),
              ),
            const SizedBox(height: 6),
            TextField(
              controller: _word,
              maxLength: 30,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.go,
              onSubmitted: _choose,
              style: T.body(18, weight: 650),
              decoration: InputDecoration(
                hintText: 'Or type your own',
                hintStyle: T.body(18, color: const Color(0xB317161C), weight: 600),
                counterText: '',
                filled: true,
                fillColor: const Color(0x59FFFFFF),
                contentPadding: const EdgeInsets.fromLTRB(24, 18, 8, 18),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                suffixIcon: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Dot(SolarIconsBold.arrowRight, 'Use this word', bg: C.ink, fg: C.paper, onTap: () => _choose(_word.text)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _canvas(bool open) {
    final g = widget.m.g!, me = widget.room.me.id;
    final wait = _untilOpen, ready = wait <= 0, done = (g['done'] as List).contains(me);
    final can = open && ready && !done;
    return Column(
      key: const ValueKey('canvas'),
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(child: Text('${g['word']}', style: T.display(32))),
              ),
            ),
            const SizedBox(width: 10),
            Pill(
              done ? 'Done' : "I'm done",
              small: true,
              wide: false,
              icon: SolarIconsBold.checkCircle,
              onTap: can ? () => widget.room.act({'done': true}) : null,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Flexible(
          child: Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Pad(_ink, enabled: can),
                if (!ready) _Ready(DateTime.now().add(Duration(milliseconds: wait))),
                if (!open) const _Stamp("Time's up"),
                if (open && done) const _Stamp('Waiting for the others'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        IgnorePointer(
          ignoring: !can,
          child: AnimatedOpacity(opacity: can ? 1 : .45, duration: Ease.base, child: InkTools(_ink)),
        ),
      ],
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready(this.end);
  final DateTime end;
  @override
  Widget build(BuildContext context) => Countdown(
    endsAt: end,
    span: const Duration(milliseconds: Doodle.readyMs),
    size: 150,
    loud: false,
  );
}

class _Stamp extends StatelessWidget {
  const _Stamp(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Rise(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(30)),
      child: Text(text, style: T.display(22, color: C.paper)),
    ),
  );
}

/// All drawings side by side, for voting and for the result.
class _Gallery extends StatelessWidget {
  const _Gallery(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;

  @override
  Widget build(BuildContext context) {
    final g = m.g!, me = room.me.id;
    final options = (g['options'] as List).cast<String>(), mine = g['mine'] as String?, votes = (g['votes'] as Map?)?.cast<String, String>();
    final over = m.winners != null, playing = m.seats.contains(me);
    final list = over
        ? [
            for (final s in m.all)
              if ((room.art[m.artKey(s)] ?? const []).isNotEmpty) s,
          ]
        : [...options];
    // The winner comes first, clear of the result card.
    if (over) list.sort((a, b) => (m.winners!.contains(a) ? 0 : 1) - (m.winners!.contains(b) ? 0 : 1));
    final two = m.seats.length == 2;
    return Column(
      children: [
        Status(
          over
              ? '${g['word']}'
              : g['revote'] == true
              ? 'Tied. Vote again'
              : 'Which one is best?',
          sub: over
              ? null
              : !playing
              ? '${(g['voted'] as List).length} of ${m.seats.length} voted'
              : mine != null
              ? 'Tap another to change your mind'
              : two
              ? m.seats.any((s) => room.player(s)?.isBot ?? false)
                    ? 'The CPU votes too'
                    : 'You both have to agree. Talk it out'
              : 'Not your own, obviously',
        ),
        const SizedBox(height: 10),
        Expanded(
          child: LayoutBuilder(
            builder: (_, b) {
              final cols = list.length <= 2 && b.maxHeight > b.maxWidth * 1.25 ? 1 : 2;
              final rows = max(1, (list.length / cols).ceil());
              final side = min((b.maxWidth - (cols - 1) * 12) / cols, max((b.maxHeight - (rows - 1) * 12) / rows - 40, 130.0));
              return Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(bottom: m.phase == Phase.roundEnd ? 110 : 0),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final (i, id) in list.indexed)
                        SizedBox(
                          width: side,
                          child: Rise(
                            index: i,
                            child: _Card(
                              strokes: room.art[m.artKey(id)] ?? const [],
                              label: over
                                  ? nameOf(room, id)
                                  : id == me
                                  ? 'Yours'
                                  : 'Drawing ${i + 1}',
                              picked: mine == id && !over,
                              won: over && m.winners!.contains(id),
                              count: votes?.values.where((v) => v == id).length,
                              onTap: over || !playing
                                  ? null
                                  : () {
                                      if (id == me && !two) return nope('Not your own drawing');
                                      room.act({'vote': id});
                                    },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.strokes, required this.label, required this.picked, required this.won, required this.count, required this.onTap});
  final Strokes strokes;
  final String label;
  final bool picked, won;
  final int? count;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: picked,
    child: Tap(
      sound: 'pop',
      onTap: onTap,
      label: '$label${count == null ? '' : ', $count votes'}',
      child: AnimatedContainer(
        duration: Ease.base,
        curve: Ease.out,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: picked || won ? C.ink : const Color(0x59FFFFFF), borderRadius: BorderRadius.circular(28)),
        child: Column(
          children: [
            Sketch(strokes, replay: !Calm.on.value, radius: 23),
            SizedBox(
              height: 34,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (picked || won)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(won ? SolarIconsBold.crownMinimalistic : SolarIconsBold.checkCircle, size: 18, color: C.genda),
                    ),
                  Flexible(
                    child: Text(
                      count == null ? label : '$label, ${count == 1 ? '1 vote' : '$count votes'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.body(15, weight: 700, color: picked || won ? C.paper : C.ink),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
