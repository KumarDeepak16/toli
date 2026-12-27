import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/doodle.dart';
import '../../games/game.dart';
import '../../net/room.dart';
import '../../net/talk.dart';
import '../art.dart';
import '../buddy.dart';
import '../game_screen.dart';
import '../ink.dart';
import '../kit.dart';
import '../theme.dart';
import '../voice.dart';

class DoodleView extends StatefulWidget {
  const DoodleView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;
  @override
  State<DoodleView> createState() => _DoodleViewState();
}

class _DoodleViewState extends State<DoodleView> {
  final _word = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  void _choose(String w) {
    final t = w.trim();
    if (t.isEmpty) return nope('Type a word first');
    FocusScope.of(context).unfocus();
    widget.room.act({'word': t});
  }

  @override
  Widget build(BuildContext context) => switch (widget.m.g!['step']) {
    'pick' => _pick(),
    // Players get DrawScreen instead; only watchers land here.
    'draw' || 'collect' => const Center(child: Status('They are drawing', sub: 'You see it all in a moment')),
    _ => _Gallery(widget.m, widget.room),
  };

  Widget _pick() {
    final g = widget.m.g!, ideas = (g['ideas'] as List?)?.cast<String>();
    if (ideas == null) {
      final p = widget.room.player(g['picker'] as String);
      return Center(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Buddy(p?.look ?? const [0, 0, 0, 0, 0], size: 200, mood: Mood.think, disc: false),
              const SizedBox(height: 12),
              Status('${p?.name ?? 'Someone'} is picking', sub: 'Get your drawing finger ready'),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        const Status('You pick the word', sub: 'Everybody draws it'),
        Expanded(
          child: Center(
            child: SingleChildScrollView(padding: const EdgeInsets.symmetric(vertical: 14), child: _Cloud(ideas, _choose)),
          ),
        ),
        TextField(
          controller: _word,
          maxLength: 30,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.go,
          onSubmitted: _choose,
          style: T.body(17, weight: 600),
          decoration: InputDecoration(
            hintText: 'Or type your own',
            hintStyle: T.body(17, color: C.dim),
            counterText: '',
            filled: true,
            fillColor: C.paper,
            contentPadding: const EdgeInsets.fromLTRB(22, 17, 8, 17),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
            suffixIcon: Padding(
              padding: const EdgeInsets.all(5),
              child: Dot(SolarIconsBold.arrowRight, 'Use this word', size: 44, bg: C.ink, fg: C.paper, onTap: () => _choose(_word.text)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Ideas as pills of different sizes that drift a little.
class _Cloud extends StatefulWidget {
  const _Cloud(this.ideas, this.onPick);
  final List<String> ideas;
  final void Function(String) onPick;
  @override
  State<_Cloud> createState() => _CloudState();
}

class _CloudState extends State<_Cloud> with SingleTickerProviderStateMixin {
  static const _sizes = [23.0, 17.0, 19.0, 16.0, 21.0, 18.0], _tilts = [-.03, .02, 0.0, .035, -.02];
  static const _tints = [Color(0xFFFFD66B), Color(0xFFFFB8D2), Color(0xFFBFD6FF), Color(0xFFB9EDCF), C.paper, Color(0xFFFFC9A8), Color(0xFFD8CBFF)];
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 7));

  @override
  void initState() {
    super.initState();
    if (!Calm.on.value) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 9,
    runSpacing: 11,
    children: [
      for (final (i, w) in widget.ideas.indexed)
        Rise(
          index: i,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, child) {
              final a = _c.value * 2 * pi + i * 1.7;
              return Transform.translate(offset: Offset(sin(a) * 2.5, cos(a) * 3.5), child: child);
            },
            child: Transform.rotate(
              angle: _tilts[i % _tilts.length],
              child: Tap(
                onTap: () => widget.onPick(w),
                label: w,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: _sizes[i % _sizes.length] * .85, vertical: _sizes[i % _sizes.length] * .5),
                  decoration: lit(_tints[i % _tints.length], radius: 40),
                  child: Text(w, style: T.body(_sizes[i % _sizes.length], weight: 680, height: 1.1)),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// The whole screen is paper. Tools float on top.
class DrawScreen extends StatefulWidget {
  const DrawScreen(this.m, this.room, this.talk, {super.key});
  final MatchView m;
  final Room room;
  final Talk talk;
  @override
  State<DrawScreen> createState() => _DrawScreenState();
}

class _DrawScreenState extends State<DrawScreen> {
  late final Drawing _ink = Drawing(
    onStroke: (s) => widget.room.act({'s': s}),
    onUndo: () => widget.room.act({'undo': true}),
    onClear: () => widget.room.act({'clear': true}),
  );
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
  void didUpdateWidget(DrawScreen old) {
    super.didUpdateWidget(old);
    _arm();
  }

  /// Rebuilds once when the "get ready" moment is over.
  void _arm() {
    _open?.cancel();
    if (_untilOpen > 0) _open = Timer(Duration(milliseconds: _untilOpen), () => mounted ? setState(() {}) : null);
  }

  int get _untilOpen {
    final m = widget.m, secs = m.g!['secs'] as int;
    if (m.g!['step'] != 'draw' || m.endsAt == null || m.span.inMilliseconds < secs * 1000) return 0;
    return m.endsAt!.difference(DateTime.now()).inMilliseconds - secs * 1000;
  }

  @override
  void dispose() {
    _open?.cancel();
    _ink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.m.g!, open = g['step'] == 'draw', done = (g['done'] as List).contains(widget.room.me.id);
    final wait = _untilOpen, ready = wait <= 0, can = open && ready && !done;
    final edge = MediaQuery.paddingOf(context);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: Pad(_ink, enabled: can)),
          Positioned(
            top: edge.top + 6,
            left: 10,
            right: 10,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Glass(
                  radius: 28,
                  fill: .9,
                  pad: const EdgeInsets.fromLTRB(8, 6, 6, 6),
                  child: Row(
                    children: [
                      if (ready) clock(widget.m, size: 42) else const SizedBox(width: 42, height: 42, child: Icon(SolarIconsBold.pen, size: 22)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('Draw', style: T.body(12.5, color: C.dim, height: 1.1)),
                            FittedBox(child: Text('${g['word']}', style: T.display(23))),
                          ],
                        ),
                      ),
                      MicDot(widget.room, widget.talk, size: 42),
                      const SizedBox(width: 6),
                      Pill(done ? 'Sent' : 'Done', small: true, wide: false, onTap: can ? () => widget.room.act({'done': true}) : null),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: edge.bottom + 8,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: AnimatedSlide(
                  offset: Offset(0, can ? 0 : 1.4),
                  duration: Ease.slow,
                  curve: Ease.out,
                  child: Glass(radius: 30, fill: .9, pad: const EdgeInsets.fromLTRB(10, 6, 10, 10), child: InkTools(_ink)),
                ),
              ),
            ),
          ),
          if (!ready) Center(child: _Ready(DateTime.now().add(Duration(milliseconds: wait)))),
          if (!open) const Center(child: _Stamp("Time's up")),
          if (open && done) const Center(child: _Stamp('Waiting for the others')),
        ],
      ),
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready(this.end);
  final DateTime end;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const GameArt('doodle', size: 140),
      Countdown(
        endsAt: end,
        span: const Duration(milliseconds: Doodle.readyMs),
        size: 96,
        loud: false,
      ),
    ],
  );
}

class _Stamp extends StatelessWidget {
  const _Stamp(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Rise(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(28)),
      child: Text(text, style: T.display(20, color: C.paper)),
    ),
  );
}

/// All drawings side by side, for voting and for the result.
class _Gallery extends StatelessWidget {
  const _Gallery(this.m, this.room);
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
        decoration: BoxDecoration(color: picked || won ? C.ink : const Color(0x99FFFFFF), borderRadius: BorderRadius.circular(28)),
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
                      child: Icon(won ? SolarIconsBold.crownMinimalistic : SolarIconsBold.checkCircle, size: 18, color: C.sun),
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
