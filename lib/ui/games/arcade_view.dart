import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../core/app.dart';
import '../../core/arcade.dart';
import '../../games/arcade.dart';
import '../../games/game.dart';
import '../../net/room.dart';
import '../../net/talk.dart';
import '../buddy.dart';
import '../game_screen.dart';
import '../kit.dart';
import '../more.dart';
import '../theme.dart';

/// Tower, 2048, HexGL and Maze: the game itself in a web page over the whole screen, and on
/// top of it what makes it a match: the places, the time, three, two, one, and how it ended for you.
class ArcadeView extends StatefulWidget {
  const ArcadeView(this.m, this.room, this.talk, {super.key, required this.onLeave});
  final MatchView m;
  final Room room;
  final Talk talk;
  final VoidCallback onLeave;
  @override
  State<ArcadeView> createState() => _ArcadeViewState();
}

class _ArcadeViewState extends State<ArcadeView> {
  /// Height of everything in the bar over the game.
  static const bar = 44.0;

  WebViewController? _web;
  bool _broken = false;
  int? _count;
  Timer? _ticks, _soon;
  StreamSubscription<(String, Json)>? _notes;

  /// Games whose page can also show how somebody else plays.
  bool get _shows => m.kind == 'tower';

  /// Everyone is on the same board, so each phone tells the others where it is.
  bool get _shared => m.kind == 'maze';

  /// Whose game this phone shows, now that the own one is over.
  String? _seen;

  /// Who looks at whom.
  final Map<String, String?> _eyes = {};

  MatchView get m => widget.m;
  Json get g => m.g!;
  String get me => widget.room.me.id;
  bool get _race => Arcade.races.contains(m.kind);
  bool get playing => m.seats.contains(me);
  String get step => g['step'] as String;
  List<String> get done => (g['done'] as List).cast();

  @override
  void initState() {
    super.initState();
    _follow(null);
    if (_shows || _shared) _notes = widget.room.signals.listen(_onNote);
  }

  bool _opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Once, but only here is it known how much of the screen the system covers.
    if (_opened || !playing && !_shows && !_shared) return;
    _opened = true;
    final pad = MediaQuery.paddingOf(context);
    _open(pad.top + 6 + bar, pad.bottom);
  }

  @override
  void didUpdateWidget(ArcadeView old) {
    super.didUpdateWidget(old);
    _follow(old.m);
  }

  @override
  void dispose() {
    _ticks?.cancel();
    _soon?.cancel();
    _notes?.cancel();
    super.dispose();
  }

  Future<void> _open(double top, double bottom) async {
    // None in tests and on a computer.
    if (WebViewPlatform.instance == null) return;
    try {
      final server = await ArcadeServer.shared;
      final web = WebViewController();
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setBackgroundColor(C.tint(C.game(m.kind), .7));
      await web.addJavaScriptChannel('Toli', onMessageReceived: (x) => _heard(x.message));
      final home = server.page(m.kind, seed: g['seed'] as int, sound: store.flag('sound'), top: top, bottom: bottom, more: _shared ? _table : '');
      // The page never leaves this phone.
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) => Uri.parse(r.url).authority == home.authority ? NavigationDecision.navigate : NavigationDecision.prevent,
          onWebResourceError: (e) => (e.isForMainFrame ?? false) && mounted ? setState(() => _broken = true) : null,
        ),
      );
      if (web.platform case final AndroidWebViewController a) await a.setMediaPlaybackRequiresUserGesture(false);
      if (!mounted) return;
      setState(() => _web = web);
      await web.loadRequest(home);
    } catch (e) {
      debugPrint('arcade: $e');
      if (mounted) setState(() => _broken = true);
    }
  }

  /// The maze shows the players as they are here, so it gets a picture of each.
  Future<void> _sendFaces() async {
    final looks = [
      for (final id in m.all) widget.room.player(id)?.look ?? const [0, 0, 0, 0, 0],
    ];
    await Art.forLooks(looks);
    for (final (i, look) in looks.indexed) {
      final rec = ui.PictureRecorder();
      BuddyPainter(look, Mood.happy, images: [for (final n in Art.namesFor(look)) Art.of(n)], disc: false).paint(Canvas(rec), const Size.square(168));
      final pic = rec.endRecording(), img = await pic.toImage(168, 168), png = await img.toByteData(format: ui.ImageByteFormat.png);
      pic.dispose();
      img.dispose();
      if (!mounted || png == null) return;
      _web?.runJavaScript('arcade.face($i, "data:image/png;base64,${base64Encode(png.buffer.asUint8List())}")');
    }
  }

  void _heard(String text) {
    if (!mounted) return;
    final Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException {
      return;
    }
    if (j is! Map) return;
    switch (j['k']) {
      case 'ready':
        if (_shared) unawaited(_sendFaces());
        if (!playing) {
          _tellFriends();
          if (_shared && step == 'run') _web?.runJavaScript('arcade.go()');
          return _lookOn();
        }
        widget.room.act({'ready': true});
        _tellFriends();
        // Late: the others are running already.
        if (step == 'run') _web?.runJavaScript('arcade.go()');
      case 'score' when m.phase == Phase.play:
        widget.room.act({'score': intOf(j['n'])});
      case 'over' when m.phase == Phase.play:
        widget.room.act({'score': intOf(j['n']), 'over': true});
      case 'peek':
        widget.room.signal('*', {'k': 'peek', 'r': _round, 's': j['s']});
      case 'buzz':
        j['hard'] == true ? Buzz.bad() : Buzz.light();
    }
  }

  void _follow(MatchView? old) {
    final was = old?.g;
    if (step == 'go' && was?['step'] != 'go') _countDown();
    if (step == 'run' && was?['step'] != 'run') {
      _ticks?.cancel();
      _count = null;
      _web?.runJavaScript('arcade.go()');
      if (was != null) Sound.play('turn');
    }
    if (m.phase != Phase.play && old?.phase == Phase.play) _web?.runJavaScript('arcade.stop()');
    if (old != null && m.phase == Phase.play) _tellFriends();
    if (_shows && old != null) _lookOn();
    // Everyone hears when somebody is out.
    if (was != null && done.length > (was['done'] as List).length && done.last != me) Sound.play('pop', .7);
  }

  String get _round => '${m.id}/${m.round}';

  /// Everyone still playing, the best first, and people before CPUs: they are more fun to watch.
  List<String> get _stage {
    final scores = g['scores'] as Map;
    int rank(String id) => (widget.room.player(id)?.isBot ?? true ? 0 : 1 << 30) + (scores[id] as int? ?? 0);
    return [
      for (final id in m.seats)
        if (id != me && !done.contains(id)) id,
    ]..sort((a, b) => rank(b).compareTo(rank(a)));
  }

  /// Out, or never in: after a moment for the bad news the others' games come on. When the one
  /// on screen is out too, the next one follows.
  void _lookOn() {
    if (m.phase != Phase.play) {
      _soon?.cancel();
      if (_seen != null) _see(null);
      return;
    }
    if (step != 'run' || playing && !done.contains(me)) return;
    final seen = _seen;
    if (seen != null && _stage.contains(seen)) {
      _web?.runJavaScript('arcade.watchScore(${(g['scores'] as Map)[seen] ?? 0})');
    } else if (_stage.isNotEmpty && !(_soon?.isActive ?? false)) {
      _soon = Timer(const Duration(milliseconds: 1500), () => mounted && m.phase == Phase.play && _stage.isNotEmpty ? _see(_stage.first) : null);
    }
  }

  void _see(String? id) {
    _seen = id;
    widget.room.signal('*', {'k': 'watch', 'r': _round, 'id': id});
    if (id == null) return;
    _web?.runJavaScript('arcade.watch(${jsonEncode({'cpu': widget.room.player(id)?.isBot ?? false, 'n': (g['scores'] as Map)[id] ?? 0})})');
    setState(() {});
  }

  void _turn(int by) {
    final all = _stage..sort();
    if (all.isNotEmpty) _see(all[(all.indexOf(_seen ?? '') + by) % all.length]);
  }

  static String _hex(Color c) => (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');

  /// The colour of each player, or the next free one when two have the same.
  Map<String, Color> get _colors {
    final out = <String, Color>{};
    for (final id in m.all) {
      final own = lookColor(widget.room.player(id)?.look ?? const [0, 0, 0, 0, 0]);
      out[id] = [own, ...C.looks].firstWhere((c) => !out.containsValue(c), orElse: () => own);
    }
    return out;
  }

  /// Which maze, who I am in it, and my colour.
  String get _table {
    final o = m.opts;
    return '&form=${intOf(o['form']) ?? 0}&level=${intOf(o['level']) ?? 0}&seat=${max(0, m.all.indexOf(me))}&me=${_hex(_colors[me] ?? C.ink)}${playing ? '' : '&look=1'}';
  }

  /// From another phone straight into the page, so nothing but numbers gets through.
  static bool _plain(Object? s) => s is List && s.length >= 8 && s.length <= 80 && s.every((x) => x is num && x.isFinite);

  void _onNote((String, Json) note) {
    final (from, d) = note;
    if (d['r'] != _round) return;
    switch (d['k']) {
      case 'watch':
        _eyes[from] = d['id'] is String ? d['id'] as String : null;
        _web?.runJavaScript('arcade.watched = ${_eyes.containsValue(me)}');
      case 'peek' when from == _seen:
        if (_plain(d['s'])) _web?.runJavaScript('arcade.onPeek(${jsonEncode(d['s'])})');
      case 'peek' when _shared && m.seats.contains(from) && _plain(d['s']):
        _web?.runJavaScript('arcade.onSpot(${m.all.indexOf(from)}, ${jsonEncode(d['s'])})');
    }
  }

  /// A race shows the others too.
  void _tellFriends() {
    if (!_race) return;
    final scores = g['scores'] as Map, colors = _colors;
    final all = [
      for (final (i, id) in m.all.indexed)
        if (id != me && m.seats.contains(id)) {'i': i, 'n': scores[id] ?? 0, 'c': '#${_hex(colors[id]!)}', 'cpu': widget.room.player(id)?.isBot ?? false},
    ];
    _web?.runJavaScript('arcade.friends = ${jsonEncode(all)}');
  }

  void _countDown() {
    void show() {
      final left = max(0, m.endsAt?.difference(DateTime.now()).inMilliseconds ?? 0), n = min(3, (left / 1000).ceil());
      if (n == _count || n == 0) return;
      setState(() => _count = n);
      Sound.play('tick');
      Buzz.light();
    }

    // Set now: this may run while the widget is being built.
    _count = 3;
    Sound.play('tick');
    _ticks?.cancel();
    _ticks = Timer.periodic(const Duration(milliseconds: 60), (_) => mounted ? show() : null);
  }

  @override
  Widget build(BuildContext context) {
    final web = _web, out = done.contains(me) && m.phase == Phase.play, line = _race && (g['scores'] as Map)[me] == Arcade.lap;
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: C.tint(C.game(m.kind), .7),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (web != null)
            RepaintBoundary(
              child: WebViewWidget(
                controller: web,
                // Every touch belongs to the game at once, with no waiting for swipes.
                gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
              ),
            ),
          if (_broken)
            const _Over('Could not open', 'This phone needs a newer Android System WebView')
          else if (_seen != null)
            const SizedBox()
          else if (!playing && (!_shared || step == 'load'))
            const _Over('You are watching', 'The places are above')
          else if (step == 'load')
            const _Over('Loading', 'Everyone starts together')
          else if (_count case final n? when step == 'go')
            _Number(n)
          else if (out)
            _Over(line ? 'Finished!' : 'You are out', m.seats.length > done.length ? 'The others are still going' : null, look: widget.room.me.look),
          Positioned(
            left: 12,
            right: 12,
            top: pad.top + 6,
            child: Row(
              children: [
                Dot(SolarIconsOutline.altArrowLeft, 'Leave game', size: bar, bg: _glass, onTap: widget.onLeave),
                const SizedBox(width: 8),
                Expanded(child: Center(child: Places(m, widget.room))),
                const SizedBox(width: 8),
                Container(
                  width: bar,
                  height: bar,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: _glass, shape: BoxShape.circle),
                  child: clock(m, size: bar - 6),
                ),
                const SizedBox(width: 8),
                DecoratedBox(
                  decoration: const BoxDecoration(color: _glass, shape: BoxShape.circle),
                  child: MoreDot(widget.room, kind: m.kind, size: bar, onLeave: widget.onLeave),
                ),
              ],
            ),
          ),
          if (_seen case final id? when m.phase == Phase.play)
            Positioned(
              left: 12,
              right: 12,
              bottom: pad.bottom + 18,
              child: Center(
                child: Watching(widget.room, id, many: _stage.length > 1, onTurn: _turn),
              ),
            ),
          // Voice, sounds and chat fold into one button, out of reach of the thumbs that play. The maze needs that place itself.
          Positioned(
            right: 12,
            top: _shared ? null : pad.top + bar + 104,
            bottom: _shared ? pad.bottom + 14 : null,
            child: FloatDock(widget.room, widget.talk),
          ),
        ],
      ),
    );
  }
}

const _glass = Color(0xE6FFFFFF);

/// Whose game is on screen, and the way to the next one.
class Watching extends StatelessWidget {
  const Watching(this.room, this.id, {super.key, required this.many, required this.onTurn});
  final Room room;
  final String id;
  final bool many;
  final ValueChanged<int> onTurn;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(
      color: const Color(0xF7FFFFFF),
      borderRadius: BorderRadius.circular(32),
      boxShadow: const [BoxShadow(color: Color(0x332A2550), blurRadius: 22, offset: Offset(0, 8))],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (many) Dot(SolarIconsOutline.altArrowLeft, 'Watch the one before', size: 48, bg: C.mist, onTap: () => onTurn(-1)),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Buddy(room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: 40, alive: false, mood: Mood.happy),
              const SizedBox(width: 9),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Watching', style: T.body(12.5, color: C.dim, height: 1.15)),
                    Text(nameOf(room, id), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body(16.5, weight: 680, height: 1.15)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (many) Dot(SolarIconsOutline.altArrowRight, 'Watch the next one', size: 48, bg: C.mist, onTap: () => onTurn(1)),
      ],
    ),
  );
}

/// Who is first, second and third right now, in one pill. Faces change places as scores come in.
/// You are always in it.
class Places extends StatelessWidget {
  const Places(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;

  static const _slot = 66.0;

  @override
  Widget build(BuildContext context) {
    final scores = (m.g!['scores'] as Map).cast<String, int>(),
        done = (m.g!['done'] as List).cast<String>(),
        me = room.me.id,
        race = Arcade.races.contains(m.kind);
    final order = [...m.seats]..sort((a, b) => (scores[b] ?? 0).compareTo(scores[a] ?? 0));
    return LayoutBuilder(
      builder: (_, b) {
        final fits = max(1, min(3, (b.maxWidth - 8) ~/ _slot));
        final shown = order.take(fits).toList();
        if (order.contains(me) && !shown.contains(me)) shown.last = me;
        return Container(
          width: shown.length * _slot + 8,
          height: _ArcadeViewState.bar,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(_ArcadeViewState.bar / 2)),
          child: Stack(
            children: [
              for (final id in [...shown]..sort())
                AnimatedPositioned(
                  key: ValueKey(id),
                  duration: Ease.slow,
                  curve: Ease.out,
                  left: shown.indexOf(id) * _slot,
                  top: 0,
                  bottom: 0,
                  width: _slot,
                  child: Semantics(
                    label: '${nameOf(room, id)}, place ${order.indexOf(id) + 1}, ${race ? '${(scores[id] ?? 0) ~/ 10} percent' : scores[id]}',
                    excludeSemantics: true,
                    child: AnimatedContainer(
                      duration: Ease.base,
                      padding: const EdgeInsets.only(left: 2, right: 6),
                      decoration: BoxDecoration(color: id == me ? C.ink : const Color(0x00FFFFFF), borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        children: [
                          Opacity(
                            opacity: done.contains(id) && scores[id] != Arcade.lap ? .5 : 1,
                            child: Buddy(
                              room.player(id)?.look ?? const [0, 0, 0, 0, 0],
                              size: 28,
                              alive: false,
                              mood: order.first == id ? Mood.happy : Mood.idle,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(race ? '${(scores[id] ?? 0) ~/ 10}%' : '${scores[id] ?? 0}', style: T.count(16, color: id == me ? C.paper : C.ink)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Number extends StatelessWidget {
  const _Number(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Center(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(n),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Ease.pop,
        builder: (_, v, child) => Transform.scale(
          scale: 1.5 - .5 * v,
          child: Opacity(opacity: v.clamp(0, 1), child: child),
        ),
        child: Container(
          width: 132,
          height: 132,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: C.paper, shape: BoxShape.circle),
          child: Text('$n', style: T.count(92)),
        ),
      ),
    ),
  );
}

/// A short word over the game.
class _Over extends StatelessWidget {
  const _Over(this.title, this.text, {this.look});
  final String title;
  final String? text;
  final List<int>? look;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ColoredBox(
      color: const Color(0x4D15141B),
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.fromLTRB(26, 18, 26, 20),
          decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(30)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (look != null) Buddy(look!, size: 96, disc: false, mood: title == 'Finished!' ? Mood.cheer : Mood.sad),
              Text(title, style: T.display(28), textAlign: TextAlign.center),
              if (text != null)
                Text(
                  text!,
                  style: T.body(15.5, color: C.dim),
                  textAlign: TextAlign.center,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
