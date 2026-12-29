import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/doodle.dart';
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
        const Status('You pick the word', sub: 'Swipe around. Everybody draws it'),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            // From edge to edge, whatever the rest of the page leaves free.
            child: OverflowBox(maxWidth: MediaQuery.sizeOf(context).width, child: _Cloud(ideas, _choose)),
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

/// All the words, on a ball that turns under the finger: large in the middle, small and tilted
/// towards the edge. It goes round in every direction and never ends.
class _Cloud extends StatefulWidget {
  const _Cloud(this.ideas, this.onPick);
  final List<String> ideas;
  final void Function(String) onPick;
  @override
  State<_Cloud> createState() => _CloudState();
}

class _CloudState extends State<_Cloud> with SingleTickerProviderStateMixin {
  static const _tints = [Color(0xFFFFD66B), Color(0xFFFFB8D2), Color(0xFFBFD6FF), Color(0xFFB9EDCF), C.paper, Color(0xFFFFC9A8), Color(0xFFD8CBFF)];
  static const _row = 50.0, _pad = 15.0, _gap = 8.0;

  /// It turns slowly by itself until someone touches it.
  static const _drift = Offset(-16, -7);

  late final Ticker _ticker = createTicker(_move);
  final _at = ValueNotifier(Offset.zero);
  Offset _speed = _drift;
  Duration _last = Duration.zero;
  bool _held = false;

  Size? _for;
  Size _world = Size.zero;
  List<Offset> _spots = const [];
  List<Widget> _pills = const [];

  @override
  void initState() {
    super.initState();
    _go();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _at.dispose();
    super.dispose();
  }

  void _go() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _move(Duration t) {
    final s = min(.05, (t - _last).inMicroseconds / 1e6), rest = Calm.on.value ? Offset.zero : _drift;
    _last = t;
    if (_held) return;
    _at.value += _speed * s;
    _speed = Offset.lerp(_speed, rest, 1 - exp(-s * 2.6))!;
    if (rest == Offset.zero && _speed.distance < 2) _ticker.stop();
  }

  /// Rows of words that close into a ring both ways. A short list repeats until it is full.
  void _lay(Size view) {
    final style = T.body(16, weight: 680, height: 1.1), scaler = MediaQuery.textScalerOf(context);
    final wide = [
      for (final w in widget.ideas)
        (TextPainter(
              text: TextSpan(text: w, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
            )..layout()).width.ceilToDouble() +
            _pad * 2 +
            _gap,
    ];
    final once = wide.fold(0.0, (a, b) => a + b), least = (view.height * 1.4 / _row).ceil() + 1, across = view.width * 1.4 + 180;
    final times = max(1, (least * across / once).ceil()), total = once * times;
    final rows = max(least, min((total / across).floor(), sqrt(total / _row).round()));
    final lines = List.generate(rows, (_) => <int>[]), long = List.filled(rows, 0.0);
    var sum = 0.0;
    for (var i = 0; i < wide.length * times; i++) {
      final r = min(rows - 1, sum * rows ~/ total);
      lines[r].add(i % wide.length);
      long[r] += wide[i % wide.length];
      sum += wide[i % wide.length];
    }
    _world = Size(long.reduce(max), rows * _row);
    _spots = [];
    _pills = [];
    for (final (r, line) in lines.indexed) {
      if (line.isEmpty) continue;
      final more = (_world.width - long[r]) / line.length;
      var x = r * _world.width * .37;
      for (final i in line) {
        _spots.add(Offset(x + (wide[i] + more) / 2, r * _row));
        x += wide[i] + more;
        final w = widget.ideas[i];
        _pills.add(
          Tap(
            onTap: () => widget.onPick(w),
            label: w,
            child: Container(
              width: wide[i] - _gap,
              height: _row - _gap - 4,
              alignment: Alignment.center,
              decoration: lit(_tints[(i + r) % _tints.length], radius: 22),
              child: Text(w, maxLines: 1, softWrap: false, style: style),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, b) {
      if (_for != b.biggest) {
        _for = b.biggest;
        _lay(b.biggest);
      }
      return Listener(
        onPointerDown: (_) => _held = true,
        onPointerUp: (_) => _held = false,
        onPointerCancel: (_) => _held = false,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => _speed = Offset.zero,
          onPanUpdate: (d) => _at.value += d.delta,
          onPanEnd: (d) {
            _speed = d.velocity.pixelsPerSecond;
            _go();
          },
          child: Flow(delegate: _Ball(_at, _world, _spots), children: _pills),
        ),
      );
    },
  );
}

class _Ball extends FlowDelegate {
  _Ball(this.at, this.world, this.spots) : super(repaint: at);
  final ValueNotifier<Offset> at;
  final Size world;
  final List<Offset> spots;

  static double _wrap(double v, double full) => v - full * (v / full).roundToDouble();

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints c) => const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext context) {
    final half = context.size.center(Offset.zero);
    for (var i = 0; i < context.childCount; i++) {
      final d = Offset(_wrap(spots[i].dx + at.value.dx, world.width), _wrap(spots[i].dy + at.value.dy, world.height));
      final nx = d.dx / half.dx, ny = d.dy / half.dy, far = nx * nx + ny * ny;
      if (far > 5) continue;
      final k = 1.2 / (1 + .14 * far), size = context.getChildSize(i)!, x = d.dx * k, y = d.dy * k;
      if (x.abs() - size.width * k / 2 > half.dx || y.abs() - size.height * k / 2 > half.dy) continue;
      // Fades where the page above and below begins.
      final edge = ((half.dy - y.abs()) / 34).clamp(0.0, 1.0);
      if (edge == 0) continue;
      context.paintChild(
        i,
        opacity: edge,
        transform: Matrix4.identity()
          ..translateByDouble(half.dx + x, half.dy + y, 0, 1)
          ..multiply(
            Matrix4.identity()
              ..setEntry(3, 2, .0014)
              ..rotateY(nx * .5)
              ..rotateX(-ny * .5),
          )
          ..scaleByDouble(k, k, 1, 1)
          ..translateByDouble(-size.width / 2, -size.height / 2, 0, 1),
      );
    }
  }

  @override
  bool shouldRepaint(_Ball old) => old.spots != spots || old.world != world;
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
                  // Out of the way while the finger is down, so the whole sheet can be used.
                  child: ValueListenableBuilder(
                    valueListenable: _ink.drawing,
                    builder: (_, on, child) => AnimatedOpacity(opacity: on ? .15 : 1, duration: Ease.fast, child: child),
                    child: Glass(radius: 30, fill: .9, pad: const EdgeInsets.fromLTRB(8, 6, 8, 8), child: InkTools(_ink)),
                  ),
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
class _Gallery extends StatefulWidget {
  const _Gallery(this.m, this.room);
  final MatchView m;
  final Room room;
  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  MatchView get m => widget.m;
  Room get room => widget.room;

  /// Shown at once. The host's answer takes a moment, and until then a tap seemed to do nothing.
  String? _mine;

  @override
  Widget build(BuildContext context) {
    final g = m.g!, me = room.me.id;
    final options = (g['options'] as List).cast<String>(), mine = _mine ?? g['mine'] as String?, votes = (g['votes'] as Map?)?.cast<String, String>();
    final over = m.winners != null, playing = m.seats.contains(me), two = m.seats.length == 2;
    // Same place from the first look to the result.
    final list = (g['shown'] as List? ?? options).cast<String>();
    bool canVote(String id) => !over && playing && options.contains(id) && (id != me || two);
    String label(String id) => over ? nameOf(room, id) : (id == me ? 'Yours' : 'Drawing ${list.indexOf(id) + 1}');
    void vote(String id) {
      if (id == mine) return;
      Buzz.solid();
      setState(() => _mine = id);
      room.act({'vote': id});
    }

    return Column(
      children: [
        Status(
          over
              ? '${g['word']}'
              : mine != null && playing
              ? 'Vote is in'
              : 'Which one is best?',
          sub: over
              ? null
              : !playing || mine != null
              ? '${max((g['voted'] as List).length, mine == null ? 0 : 1)} of ${m.seats.length} voted'
              : 'One vote each. Tap a drawing to see it big',
        ),
        const SizedBox(height: 10),
        Expanded(
          child: LayoutBuilder(
            builder: (_, b) {
              final rows = max(1, (list.length / 2).ceil());
              final side = min((b.maxWidth - 12) / 2, max((b.maxHeight - (rows - 1) * 12) / rows - _Card.foot, 120.0));
              return Center(
                child: SingleChildScrollView(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final (i, id) in list.indexed)
                        SizedBox(
                          key: ValueKey(id),
                          width: side,
                          child: Rise(
                            index: i,
                            child: _Card(
                              strokes: room.art[m.artKey(id)] ?? const [],
                              label: label(id),
                              picked: mine == id && !over,
                              won: over && m.winners!.contains(id),
                              dim: !over && !options.contains(id),
                              count: votes?.values.where((v) => v == id).length,
                              onOpen: () => _showBig(context, id, label(id), canVote(id) ? () => vote(id) : null),
                              onVote: canVote(id) ? () => vote(id) : null,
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

  /// One drawing as large as the phone allows. Closes by itself when voting ends.
  Future<void> _showBig(BuildContext context, String id, String label, VoidCallback? onVote) => sheet<void>(
    context,
    (c) => ListenableBuilder(
      listenable: room.match,
      builder: (c, _) {
        final now = room.match.value, open = now != null && now.id == m.id && now.round == m.round && now.winners == null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, textAlign: TextAlign.center, style: T.display(24)),
            const SizedBox(height: 12),
            DecoratedBox(
              decoration: BoxDecoration(color: C.mist, borderRadius: BorderRadius.circular(28)),
              child: Padding(padding: const EdgeInsets.all(5), child: Sketch(room.art[m.artKey(id)] ?? const [], radius: 23)),
            ),
            const SizedBox(height: 16),
            if (open && onVote != null) ...[
              Pill(
                'Vote for this one',
                onTap: () {
                  Navigator.pop(c);
                  onVote();
                },
              ),
              const SizedBox(height: 10),
            ],
            Pill('Close', color: C.paper, onTap: () => Navigator.pop(c)),
          ],
        );
      },
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.strokes,
    required this.label,
    required this.picked,
    required this.won,
    required this.dim,
    required this.count,
    required this.onOpen,
    required this.onVote,
  });
  final Strokes strokes;
  final String label;
  final bool picked, won, dim;
  final int? count;
  final VoidCallback onOpen;
  final VoidCallback? onVote;

  /// Everything below the drawing, frame included.
  static const foot = 92.0;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: Ease.base,
    opacity: dim ? .4 : 1,
    child: AnimatedContainer(
      duration: Ease.base,
      curve: Ease.out,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: picked || won ? C.ink : const Color(0x99FFFFFF), borderRadius: BorderRadius.circular(26)),
      child: Column(
        children: [
          Tap(
            sound: 'pop',
            onTap: onOpen,
            label: '$label${count == null ? '' : ', $count votes'}. See it big',
            child: Stack(
              children: [
                Sketch(strokes, replay: !Calm.on.value, radius: 21),
                const Positioned(right: 8, top: 8, child: Icon(SolarIconsOutline.maximizeSquareMinimalistic, size: 18, color: C.dim)),
              ],
            ),
          ),
          SizedBox(
            height: 32,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (won)
                  const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Icon(SolarIconsBold.crownMinimalistic, size: 18, color: C.sun),
                  ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, maxLines: 1, style: T.body(15, weight: 700, color: picked || won ? C.paper : C.ink)),
                  ),
                ),
              ],
            ),
          ),
          if (count != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(count == 1 ? '1 vote' : '$count votes', style: T.body(13.5, height: 1.1, color: won ? const Color(0xCCFFFFFF) : C.dim)),
            ),
          // Keeps its room when there is no button, so cards stay level.
          if (count == null)
            SizedBox(
              height: 46,
              child: onVote == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Pill(
                        picked ? 'Voted' : 'Vote',
                        icon: picked ? SolarIconsBold.checkCircle : null,
                        small: true,
                        color: picked ? C.paper : C.sun,
                        onTap: onVote,
                      ),
                    ),
            ),
        ],
      ),
    ),
  );
}
