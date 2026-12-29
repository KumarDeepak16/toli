import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../games/game.dart';
import '../../games/sort.dart';
import '../../net/room.dart';
import '../buddy.dart';
import '../game_screen.dart';
import '../kit.dart';
import '../theme.dart';

/// The drinks, by number.
const _drinks = [
  Color(0xFFF7408A), Color(0xFFFFB020), Color(0xFF3B78FF), Color(0xFF1FAF6B), Color(0xFF9A6BFF), Color(0xFFFF5A2E), //
  Color(0xFF4CCBF2), Color(0xFFB7E03A), Color(0xFF8E5531), Color(0xFF474B63), Color(0xFFFFB9D3),
];
const _names = ['rose', 'mango', 'blue', 'green', 'violet', 'orange', 'sky', 'lime', 'cola', 'black', 'pink'];

/// 95000 ms as 1:35.
String clockText(int ms) => '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';

/// One pour on its way.
class _Pour {
  _Pour(this.a, this.b, this.n, this.color);
  final int a, b, n, color;
  double ms = 0;
  static const come = 150.0, flow = 260.0, back = 130.0, all = come + flow + back;

  /// 0..1 of what has moved over.
  double get part => Curves.easeInOut.transform(((ms - come) / flow).clamp(0, 1));
  bool get wet => ms > come && ms < come + flow;
}

class SortView extends StatefulWidget {
  const SortView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;
  @override
  State<SortView> createState() => _SortViewState();
}

class _SortViewState extends State<SortView> with SingleTickerProviderStateMixin {
  Glasses _now = const [];
  final List<Glasses> _back = [];
  final List<_Pour> _pours = [];

  /// Which table is on screen, and how many moves of this phone went out.
  int _table = 0, _sent = 0;
  int? _picked;

  /// Taps of a quick finger on glasses that are still being poured. They follow in order.
  final List<int> _taps = [];
  bool _moving = false;
  Timer? _next, _second;

  /// Runs only while something moves.
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier(0);
  Duration _last = Duration.zero;

  /// For each glass: how far it is lifted, how much its surface still rocks, how far its straw is in.
  List<double> _lift = const [], _rock = const [], _straw = const [];

  /// The table comes in, 0..1.
  double _in = 0;
  int _party = 0;

  Json get _g => widget.m.g!;
  Map<String, Json> get _places => {for (final e in (_g['places'] as Map).entries) e.key as String: (e.value as Map).cast()};
  String get _me => widget.room.me.id;
  int get _tables => _g['tables'] as int;

  /// Alone the tables never end, each with other drinks. This is how many are done.
  int? get _up => _g['up'] as int?;
  bool _new = false;
  bool get _playing => _places.containsKey(_me);
  int get _done => _places[_me]?['done'] as int? ?? 0;
  bool get _over => widget.m.phase != Phase.play || !_playing || _done == _tables || _places[_me]?['out'] == true;

  @override
  void initState() {
    super.initState();
    widget.room.net.addListener(_onNet);
    _second = Timer.periodic(const Duration(seconds: 1), (_) => mounted && widget.m.phase == Phase.play ? setState(() {}) : null);
    if (_playing) _lay();
  }

  @override
  void dispose() {
    widget.room.net.removeListener(_onNet);
    _next?.cancel();
    _second?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  /// Back after a drop: what was on its way is lost, so the host is right.
  void _onNet() {
    if (widget.room.net.value != Net.live || !_playing) return;
    _sent = 0;
    _check();
  }

  @override
  void didUpdateWidget(SortView old) {
    super.didUpdateWidget(old);
    final was = {for (final e in (old.m.g!['places'] as Map).entries) e.key: (e.value as Map)['done']};
    for (final MapEntry(:key, :value) in _places.entries) {
      if (key != _me && value['done'] != was[key]) Sound.play('pop', .7);
    }
    if (_up case final n? when n != old.m.g!['up']) store.beat('sharbat', n);
    if (_playing) _check();
  }

  static Glasses _glassesOf(Json g) => [for (final x in g['glasses'] as List) (x as List).cast<int>().toList()];

  void _check() {
    if (_done != _table) {
      if (_moving) return;
      _moving = true;
      // A moment for the full glasses before the next table.
      _next = Timer(const Duration(milliseconds: 1000), () {
        _moving = false;
        if (mounted && _done < _tables) setState(_lay);
      });
      return;
    }
    if (_done == _tables || (_g['n'] as int) < _sent) return;
    _sent = _g['n'] as int;
    final right = _glassesOf(_g);
    if ('$right' == '$_now') return;
    if (_new) {
      _new = false;
      return setState(_lay);
    }
    _now = right;
    _back.clear();
    _pours.clear();
    _picked = null;
    _run();
  }

  /// A fresh table from the host.
  void _lay() {
    _table = _done;
    _sent = _g['n'] as int;
    _now = _glassesOf(_g);
    _back.clear();
    _pours.clear();
    _picked = null;
    _taps.clear();
    _lift = List.filled(_now.length, 0);
    _rock = List.filled(_now.length, 0);
    _straw = [for (final x in _now) x.isNotEmpty && Sort.pure(x) ? 1 : 0];
    _in = Calm.on.value ? 1 : 0;
    _run();
  }

  void _run() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration t) {
    final ms = min(100.0, (t - _last).inMicroseconds / 1000);
    _last = t;
    var busy = false;
    if (_in < 1) {
      _in = min(1, _in + ms / 620);
      busy = true;
    }
    for (final p in _pours.toList()) {
      p.ms += ms;
      busy = true;
      if (p.wet) _rock[p.b] = 1;
      if (p.ms >= _Pour.all) {
        _pours.remove(p);
        _landed(p.b);
      }
    }
    for (var i = 0; i < _now.length; i++) {
      final to = _picked == i ? 1.0 : 0.0;
      if ((_lift[i] - to).abs() > .004) {
        _lift[i] += (to - _lift[i]) * (1 - exp(-ms / 45));
        busy = true;
      } else {
        _lift[i] = to;
      }
      if (_rock[i] > 0) {
        _rock[i] = max(0, _rock[i] - ms / 700);
        busy = true;
      }
      final full = _now[i].isNotEmpty && Sort.pure(_now[i]) && !_pours.any((p) => p.b == i);
      if (full && _straw[i] < 1) {
        _straw[i] = min(1, _straw[i] + ms / 380);
        busy = true;
      } else if (!full) {
        _straw[i] = 0;
      }
    }
    _frame.value++;
    if (!busy) _ticker.stop();
  }

  void _landed(int b) {
    if (Sort.pure(_now[b])) {
      Sound.play('star', .7);
      Buzz.solid();
      if (Sort.sorted(_now)) {
        Sound.play('home');
        setState(() => _party++);
      }
    }
    while (_taps.isNotEmpty && !_waits(_taps.first)) {
      _use(_taps.removeAt(0));
    }
  }

  bool _busy(int i) => _pours.any((p) => p.a == i || p.b == i);

  /// Several may pour into one glass at once, but none is taken before it stands still.
  bool _waits(int i) => _picked == null ? _busy(i) : _pours.any((p) => p.a == i);

  void _tap(int i) {
    if (_over || _moving || Sort.sorted(_now)) return;
    if (_taps.isEmpty && !_waits(i)) return _use(i);
    if (_taps.length < 4) _taps.add(i);
  }

  void _use(int i) {
    final from = _picked;
    Buzz.light();
    if (from == null) {
      if (_now[i].isEmpty || Sort.pure(_now[i])) return;
      Sound.play('pop', .5);
      _picked = i;
    } else if (from == i) {
      _picked = null;
    } else {
      final n = Sort.pours(_now, from, i);
      if (n == 0) {
        // Not there: then this one is meant, if there is something in it.
        _picked = _now[i].isEmpty || Sort.pure(_now[i]) || _busy(i) ? null : i;
        Sound.play('tap', .5);
      } else {
        _back.add(Sort.copy(_now));
        _pours.add(_Pour(from, i, n, _now[from].last));
        Sort.pour(_now, from, i, n);
        _picked = null;
        _sent++;
        widget.room.act({'a': from, 'b': i});
        Sound.play('pour', .9, _Pour.come.round());
      }
    }
    _run();
    setState(() {});
  }

  void _undo() {
    if (_over || _moving) return;
    // After coming back only the host remembers the moves. It sends the glasses.
    if (_back.isNotEmpty) {
      _now = _back.removeLast();
      _sent++;
    }
    _still();
    widget.room.act(const {'undo': true});
  }

  void _again() {
    if (_over || _moving) return;
    if (_back.isNotEmpty) {
      _now = _back.first;
      _back.clear();
      _sent++;
    }
    _still();
    widget.room.act(const {'again': true});
  }

  void _still() {
    setState(() {
      _pours.clear();
      _picked = null;
      _taps.clear();
    });
    _run();
  }

  void _another() {
    if (_over || _moving || Sort.sorted(_now)) return;
    _new = true;
    _sent++;
    _still();
    widget.room.act(const {'new': true});
  }

  Future<void> _give() async {
    if (_over) return;
    if (!await confirm(context, 'Give up?', 'Tables you finished still count.', 'Give up')) return;
    if (mounted && !_over) widget.room.act(const {'give': true});
  }

  int get _ran {
    final end = widget.m.endsAt;
    return end == null ? 0 : max(0, widget.m.span.inMilliseconds - end.difference(DateTime.now()).inMilliseconds);
  }

  @override
  Widget build(BuildContext context) {
    final places = _places, me = places[_me], solo = widget.m.all.length == 1;
    final rest = places.entries.where((e) => e.value['done'] != _tables && e.value['out'] != true).length;
    final finished = me != null && me['done'] == _tables, waits = _playing && _over && widget.m.phase == Phase.play && !_moving;
    return Column(
      children: [
        if (!solo) ...[_Race(widget.m, widget.room, places, _tables), const SizedBox(height: 8)],
        Row(
          children: [
            Expanded(
              child: Text(
                _up != null ? '${_now.length - Sort.spare} sharbats' : (_playing ? 'Table ${min(_table + 1, _tables)} of $_tables' : 'They are sorting'),
                style: T.display(23),
              ),
            ),
            if (_up == null) ...[
              const Icon(SolarIconsOutline.clockCircle, size: 19),
              const SizedBox(width: 6),
              Text(clockText(finished ? me['ms'] as int : _ran), style: T.count(23)),
            ],
          ],
        ),
        Expanded(
          child: !_playing
              ? Center(child: Status('$rest still sorting', sub: 'You watch this one'))
              : Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedOpacity(
                        duration: Ease.base,
                        opacity: waits ? .25 : 1,
                        child: LayoutBuilder(
                          builder: (_, b) {
                            final t = _Tray(_now.length, b.biggest);
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              // On the way down: it feels quicker than on the way up.
                              onTapDown: (d) {
                                if (t.at(d.localPosition) case final i?) _tap(i);
                              },
                              child: RepaintBoundary(
                                child: CustomPaint(size: b.biggest, painter: _Glasses(this, t)),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    if (_party > 0) Positioned.fill(child: Confetti(Party.confetti, key: ValueKey(_party))),
                    if (waits)
                      Center(
                        child: Rise(
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(26, 16, 26, 18),
                            decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(30)),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Buddy(widget.room.me.look, size: 110, disc: false, mood: finished ? Mood.cheer : Mood.sad),
                                Text(finished ? 'Done in ${clockText(me['ms'] as int)}' : 'You gave up', style: T.display(28)),
                                Text(rest == 1 ? 'One is still sorting' : '$rest are still sorting', style: T.body(15.5, color: C.dim)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        if (_playing)
          AnimatedOpacity(
            duration: Ease.base,
            opacity: _over ? 0 : 1,
            child: IgnorePointer(
              ignoring: _over,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  spacing: 10,
                  children: [
                    Pill('Undo', icon: SolarIconsBold.undoLeft, small: true, wide: false, color: C.paper, onTap: _undo),
                    Pill('Start over', icon: SolarIconsBold.restart, small: true, wide: false, color: C.paper, onTap: _again),
                    if (_up != null)
                      Pill('New one', icon: SolarIconsBold.shuffle, small: true, wide: false, color: C.paper, onTap: _another)
                    else
                      Pill('Give up', icon: SolarIconsBold.flag, small: true, wide: false, color: C.coral, onTap: _give),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Everybody and how many tables they have done.
class _Race extends StatelessWidget {
  const _Race(this.m, this.room, this.places, this.tables);
  final MatchView m;
  final Room room;
  final Map<String, Json> places;
  final int tables;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 58,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final MapEntry(key: id, value: p) in places.entries)
          Flexible(
            child: SizedBox(
              width: 58,
              child: Semantics(
                label: '${nameOf(room, id)}, ${p['done']} of $tables tables${p['out'] == true ? ', gave up' : ''}',
                excludeSemantics: true,
                child: Column(
                  children: [
                    AnimatedOpacity(
                      duration: Ease.base,
                      opacity: p['out'] == true ? .4 : 1,
                      child: Buddy(
                        room.player(id)?.look ?? const [0, 0, 0, 0, 0],
                        size: 40,
                        alive: false,
                        mood: p['done'] == tables
                            ? Mood.cheer
                            : p['out'] == true
                            ? Mood.sad
                            : Mood.happy,
                      ),
                    ),
                    const SizedBox(height: 5),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 3,
                        children: [
                          for (var i = 0; i < tables; i++)
                            Container(
                              width: 11,
                              height: 6,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(color: const Color(0x3315141B), borderRadius: BorderRadius.circular(3)),
                              alignment: Alignment.centerLeft,
                              child: AnimatedFractionallySizedBox(
                                duration: Ease.slow,
                                curve: Ease.out,
                                widthFactor: i < (p['done'] as int) ? 1 : (i == p['done'] ? (p['part'] as int) / 100 : 0),
                                heightFactor: 1,
                                child: ColoredBox(color: id == room.me.id ? C.ink : C.green),
                              ),
                            ),
                        ],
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
}

/// Where the glasses stand.
class _Tray {
  _Tray(this.n, Size s) {
    if (n == 0) return;
    final wide = n <= 5 ? n : (n / 2).ceil(), rows = (n / wide).ceil();
    slot = Size(min(s.width / wide, 92), s.height / rows);
    w = min(slot.width * .7, (slot.height - 34) / 3.5).clamp(16.0, 58.0);
    h = min(w * 3.1, max(40, slot.height - 46));
    // Rows stay close together on a tall phone.
    final step = min(slot.height, h + max(46, h * .32)), top = (s.height - step * rows) / 2;
    for (var i = 0; i < n; i++) {
      final row = i ~/ wide, inRow = min(wide, n - row * wide);
      feet.add(Offset(s.width / 2 + (i % wide - (inRow - 1) / 2) * slot.width, top + step * (row + 1) - (step - h) / 2 + 8));
    }
  }
  final int n;
  late final Size slot;
  late final double w, h;

  /// Middle of the bottom of each glass.
  final List<Offset> feet = [];

  int? at(Offset p) {
    for (var i = 0; i < feet.length; i++) {
      if ((p.dx - feet[i].dx).abs() <= slot.width / 2 && p.dy <= feet[i].dy + 16 && p.dy >= feet[i].dy - h - 26) return i;
    }
    return null;
  }
}

class _Glasses extends CustomPainter {
  _Glasses(this.s, this.t) : super(repaint: s._frame);
  final _SortViewState s;
  final _Tray t;

  double get _layer => t.h * .86 / Sort.full;

  /// Colour and height of each layer right now, bottom first.
  List<(int, double)> _layers(int i) {
    final out = <(int, double)>[];
    void add(int c, double h) => out.isNotEmpty && out.last.$1 == c ? out.last = (c, out.last.$2 + h) : out.add((c, h));
    for (final c in s._now[i]) {
      add(c, _layer);
    }
    for (final p in s._pours) {
      final rest = p.n * _layer * (1 - p.part);
      if (p.a == i) add(p.color, rest);
      if (p.b == i && out.isNotEmpty) out.last = (out.last.$1, max(0, out.last.$2 - rest));
    }
    return out;
  }

  late final Path _shape = Path()
    ..addRRect(
      RRect.fromRectAndCorners(Rect.fromLTWH(-t.w / 2, -t.h, t.w, t.h), bottomLeft: Radius.circular(t.w * .42), bottomRight: Radius.circular(t.w * .42)),
    );

  @override
  void paint(Canvas c, Size size) {
    if (t.feet.length != s._now.length) return;
    final moving = {for (final p in s._pours) p.a};
    for (var i = 0; i < t.feet.length; i++) {
      if (moving.contains(i)) continue;
      // They drop in one after another.
      final f = Ease.out.transform(((s._in * 1.5 - i / t.feet.length * .5)).clamp(0, 1));
      _glass(c, i, t.feet[i] - Offset(0, s._lift[i] * t.h * .13 + (1 - f) * -34), 0, f);
    }
    for (final p in s._pours) {
      _pour(c, p);
    }
  }

  void _pour(Canvas c, _Pour p) {
    final right = t.feet[p.b].dx > t.feet[p.a].dx || t.feet[p.b].dx == t.feet[p.a].dx && p.b.isEven, dir = right ? 1.0 : -1.0;
    final level = _layers(p.a).fold(0.0, (n, l) => n + l.$2);
    // Just as far over as it takes for the drink to reach the lip.
    final full = atan2(t.h - level, t.w / 2) + .04;
    final go = Ease.inOut.transform((p.ms / _Pour.come).clamp(0, 1)) * (1 - Ease.inOut.transform(((p.ms - _Pour.come - _Pour.flow) / _Pour.back).clamp(0, 1)));
    final lip = Offset(dir * t.w / 2, -t.h), rest = t.feet[p.a] - Offset(0, t.h * .13) + lip;
    final over = t.feet[p.b] + Offset(-dir * t.w * .12, -t.h * 1.1), at = Offset.lerp(rest, over, go)!, turn = dir * full * go;
    if (p.wet) {
      final top = t.feet[p.b].dy - _layers(p.b).fold(0.0, (n, l) => n + l.$2), f = (p.ms - _Pour.come) / _Pour.flow;
      final from = at.dy + (top - at.dy) * ((f - .82) / .18).clamp(0.0, 1.0), to = at.dy + (top - at.dy) * (f / .2).clamp(0.0, 1.0);
      c.drawLine(
        Offset(t.feet[p.b].dx - dir * t.w * .06, from),
        Offset(t.feet[p.b].dx - dir * t.w * .06, to + 2),
        Paint()
          ..color = _drinks[p.color]
          ..strokeCap = StrokeCap.round
          ..strokeWidth = t.w * .17,
      );
    }
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn)
      ..translate(-lip.dx, -lip.dy);
    _body(c, p.a, turn, 1);
    c.restore();
  }

  void _glass(Canvas c, int i, Offset foot, double turn, double shown) {
    if (shown == 0) return;
    c.drawOval(
      Rect.fromCenter(center: t.feet[i] + Offset(0, t.w * .06), width: t.w * (.9 - s._lift[i] * .2), height: t.w * .2),
      Paint()..color = const Color(0xFF2A2550).withValues(alpha: .13 * shown),
    );
    c
      ..save()
      ..translate(foot.dx, foot.dy);
    _body(c, i, turn, shown);
    c.restore();
  }

  /// A glass around its foot, turned by [turn]. The drink inside stays level.
  void _body(Canvas c, int i, double turn, double shown) {
    final layers = _layers(i), big = t.h * 3, pen = Paint(), straw = s._straw[i];
    if (straw > 0) _garnish(c, i, straw);
    c.drawPath(_shape, pen..color = Color.fromRGBO(255, 255, 255, .55 * shown));
    if (layers.isNotEmpty) {
      c
        ..save()
        ..clipPath(_shape);
      var high = layers.fold(0.0, (n, l) => n + l.$2);
      // The top one first, each lower one over it, so no gap shows between them.
      for (final (k, (color, h)) in layers.reversed.indexed) {
        c
          ..save()
          ..translate(0, -high)
          ..rotate(-turn);
        pen.color = _drinks[color];
        final rock = k == 0 ? s._rock[i] : 0.0;
        if (rock > 0) {
          final wave = Path()..moveTo(-t.w, big);
          for (var x = -t.w; x <= t.w; x += t.w / 8) {
            wave.lineTo(x, sin(x / t.w * 5 + rock * 16) * rock * t.w * .055);
          }
          c.drawPath(
            wave
              ..lineTo(t.w, big)
              ..close(),
            pen,
          );
        } else {
          c.drawRect(Rect.fromLTRB(-big, 0, big, big), pen);
        }
        if (k == 0) c.drawRect(Rect.fromLTRB(-big, 0, big, t.w * .06), Paint()..color = const Color(0x40FFFFFF));
        c.restore();
        high -= h;
      }
      c.restore();
    }
    c
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(-t.w * .34, -t.h * .9, t.w * .11, t.h * .66), Radius.circular(t.w * .06)),
        Paint()..color = Color.fromRGBO(255, 255, 255, .42 * shown),
      )
      ..drawPath(
        _shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(2, t.w * .055)
          ..color = (s._picked == i ? C.ink : const Color(0xFF8D88B5)).withValues(alpha: (s._picked == i ? 1 : .62) * shown),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, -t.h), width: t.w * 1.16, height: t.w * .15), Radius.circular(t.w * .08)),
        Paint()..color = (s._picked == i ? C.ink : const Color(0xFFFFFFFF)).withValues(alpha: shown),
      );
  }

  /// A glass that is ready gets a straw and a slice of lemon.
  void _garnish(Canvas c, int i, double f) {
    final up = Ease.pop.transform(f);
    c
      ..drawLine(
        Offset(-t.w * .02, -t.h * .8),
        Offset(-t.w * .02, -t.h * .8) + Offset(-t.w * .2, -t.h * .42) * up,
        Paint()
          ..color = C.deep(_drinks[s._now[i].first], .2)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = t.w * .11,
      )
      ..save()
      ..translate(t.w * .36, -t.h * 1.04)
      ..scale(up);
    final r = t.w * .25;
    c
      ..drawCircle(Offset.zero, r, Paint()..color = const Color(0xFFFFC928))
      ..drawCircle(Offset.zero, r * .8, Paint()..color = const Color(0xFFFFF3B8));
    for (var k = 0; k < 6; k++) {
      c.drawLine(
        Offset.zero,
        Offset.fromDirection(k * pi / 3 + .3, r * .72),
        Paint()
          ..color = const Color(0xFFFFD84D)
          ..strokeWidth = r * .16,
      );
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_Glasses o) => true;

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (var i = 0; i < min(t.feet.length, s._now.length); i++)
          CustomPainterSemantics(
            rect: Rect.fromLTWH(t.feet[i].dx - t.slot.width / 2, t.feet[i].dy - t.h, t.slot.width, t.h),
            properties: SemanticsProperties(
              label: 'Glass ${i + 1}, ${s._now[i].isEmpty ? 'empty' : 'from the top ${s._now[i].reversed.map((c) => _names[c]).join(', ')}'}',
              button: true,
              selected: s._picked == i,
              textDirection: TextDirection.ltr,
              onTap: () => s._tap(i),
            ),
          ),
      ];

  @override
  bool shouldRebuildSemantics(_Glasses o) => true;
}
