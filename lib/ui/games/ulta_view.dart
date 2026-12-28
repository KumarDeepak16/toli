import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';

import '../../core/app.dart';
import '../../core/post.dart';
import '../../core/wav.dart';
import '../../games/game.dart';
import '../../games/ulta.dart';
import '../../net/code.dart';
import '../../net/room.dart';
import '../buddy.dart';
import '../game_screen.dart';
import '../kit.dart';
import '../mic.dart';
import '../theme.dart';

/// Something to press play on: a file or an asset, its length and its shape.
class _Tape {
  _Tape(this.path, this.length, this.bars);
  final String path;
  final Duration length;
  final List<double> bars;

  /// A CPU clip. Its true shape is not known, so it gets a made up one.
  static _Tape clip(int n, {required bool back}) {
    final (file, _, ms) = Ulta.clips[n];
    final r = Random(n);
    final bars = [for (var i = 0; i < _count; i++) .25 + r.nextDouble() * .7];
    return _Tape(back ? 'assets/rev/$n.mp3' : 'assets/voice/$file.mp3', Duration(milliseconds: ms), back ? bars.reversed.toList() : bars);
  }

  static const _count = 34;
}

class UltaView extends StatefulWidget {
  const UltaView(this.m, this.room, {super.key});
  final MatchView m;
  final Room room;
  @override
  State<UltaView> createState() => _UltaViewState();
}

class _UltaViewState extends State<UltaView> with SingleTickerProviderStateMixin {
  late final _longest = Duration(seconds: intOf(widget.m.opts['rec']) ?? 8);
  late final _head = AnimationController(vsync: this);
  final _title = TextEditingController(), _guess = TextEditingController();
  _Tape? _playing;

  /// The song that came from the other side, forwards and backwards. It is turned around once the round is over.
  _Tape? _song, _back;

  /// The one sent from here, when this phone sang.
  _Tape? _sent;
  Wav? _sentRaw;

  /// What the others made of it, already turned around: the key and the tape of each player's newest try.
  final _tries = <String, (String, _Tape?)>{};

  /// The newest recording of this phone, first the own song, later the copy of the tape, and the same in reverse.
  _Tape? _take, _flip;
  Wav? _raw;

  /// The tape comes first. Recording and guessing open after it was heard.
  bool _heard = false;
  bool _fetching = false, _failed = false;

  /// Files made here, gone when the round is.
  final _files = <File>[];
  _Tape _tape(Wav w) {
    final f = File('${Directory.systemTemp.path}/ulta_${randomId(6)}.wav')..writeAsBytesSync(w.bytes);
    _files.add(f);
    return _Tape(f.path, w.length, w.bars(_Tape._count));
  }

  Json get _g => widget.m.g!;

  String get _by => _g['by'] as String;
  bool get _mine => _by == widget.room.me.id;
  bool get _over => widget.m.phase != Phase.play;
  bool get _in => widget.m.seats.contains(widget.room.me.id);

  @override
  void initState() {
    super.initState();
    _sync(null);
  }

  @override
  void didUpdateWidget(UltaView old) {
    super.didUpdateWidget(old);
    _sync(old.m.g);
  }

  @override
  void dispose() {
    _head.dispose();
    _title.dispose();
    _guess.dispose();
    if (_playing != null) Sound.hush();
    for (final f in _files) {
      f.deleteSync();
    }
    super.dispose();
  }

  void _sync(Json? was) {
    if (was?['step'] == 'sing' && _g['step'] == 'guess' && _mine) {
      _stop();
      _sent = _take;
      _sentRaw = _raw;
      _take = _flip = _raw = null;
    }
    if (_g['step'] == 'guess' && !_mine && _back == null) unawaited(_fetch());
    if (_mine) {
      for (final MapEntry(:key, :value) in (_g['copies'] as Map).cast<String, String>().entries) {
        if (_tries[key]?.$1 != value) unawaited(_hear(key, value));
      }
    }
    // The round is over: everyone hears how it really goes.
    if (_over && was != null && _g['title'] != null && widget.m.winners != null && _song != null && !_revealed) {
      _revealed = true;
      Timer(const Duration(milliseconds: 700), () => mounted ? _play(_song!) : null);
    }
  }

  bool _revealed = false;

  Future<void> _fetch() async {
    if (_g['clip'] case final int n) {
      if (n < 0 || n >= Ulta.clips.length) return;
      _back = _Tape.clip(n, back: true);
      _song = _Tape.clip(n, back: false);
      return _heardFirst();
    }
    final key = _g['tape'] as String?;
    if (key == null || _fetching) return;
    _fetching = true;
    final wav = await _load(_by, key);
    _fetching = false;
    if (!mounted) return;
    setState(() {
      _failed = wav == null;
      if (wav == null) return;
      _back = _tape(wav);
      _song = _tape(Wav.parse(wav.reversed())!);
    });
    if (wav != null) _heardFirst();
  }

  void _heardFirst() => WidgetsBinding.instance.addPostFrameCallback((_) => mounted && !_over ? _play(_back!) : null);

  Future<Wav?> _load(String from, String key) async {
    final f = await SoundPost.now?.tape(from, key);
    return f == null ? null : Wav.parse(await f.readAsBytes());
  }

  void _play(_Tape t) {
    if (_playing == t) {
      Sound.hush();
      _head.stop();
      return _ended(t);
    }
    setState(() => _playing = t);
    unawaited(Sound.play1(t.path, t.length.inSeconds + 2));
    _head
      ..duration = t.length
      ..forward(from: 0).then((_) => mounted && _playing == t ? _ended(t) : null);
  }

  void _ended(_Tape t) => setState(() {
    _playing = null;
    _heard = _heard || t == _back;
  });

  void _stop() {
    if (_playing == null) return;
    Sound.hush();
    _head.stop();
    _playing = null;
  }

  void _took(Wav w) {
    _stop();
    setState(() {
      _raw = w;
      _take = _tape(w);
      _flip = _tape(Wav.parse(w.reversed())!);
    });
    if (!_mine) widget.room.act({'copy': SoundPost.now?.keepTape(w.reversed())});
    _play(_flip!);
  }

  void _send() {
    if (_title.text.trim().isEmpty) return nope('Write the name of the song');
    FocusScope.of(context).unfocus();
    _stop();
    widget.room.act({'song': _title.text, 'tape': SoundPost.now?.keepTape(_raw!.reversed())});
  }

  /// Someone sang it back: the singer hears what came out. A CPU has no voice, so it borrows the singer's.
  Future<void> _hear(String id, String key) async {
    _tries[id] = (key, null);
    final wav = key.isEmpty ? Wav.parse(_sentRaw?.squeaky() ?? Uint8List(0)) : await _load(id, key);
    if (!mounted || wav == null || _tries[id]?.$1 != key) return;
    final t = _tape(wav);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _tries[id] = (key, t));
      if (!_over && _playing == null) _play(t);
    });
  }

  void _say() {
    if (_guess.text.trim().isEmpty) return;
    widget.room.act({'guess': _guess.text});
    _guess.clear();
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room, me = room.me.id, step = _g['step'], who = nameOf(room, _by), title = _g['title'] as String?;
    final got = (_g['right'] as List).contains(me), used = _used(me), last = (_g['last'] as Map)[me] as String?;
    final singing = step == 'sing' && !_over && _mine && _in;
    final asking = step == 'guess' && !_over && !_mine && _in && !_did(me);
    final sangIt = _take != null || (_g['copies'] as Map).containsKey(me);
    // Those the others wait for.
    final busy = step == 'sing' ? [_by] : widget.m.seats.where((s) => s != me && s != _by && !_did(s)).toList();
    final one = busy.length == 1 ? nameOf(room, busy.first) : null;
    final (String text, String? sub) = _over
        ? (title ?? 'No song this time', null)
        : singing
        ? (_take == null ? ('Sing something', 'Up to ${_longest.inSeconds} seconds') : ('Name it and send', null))
        : step == 'sing'
        ? ('$who is singing', null)
        : asking
        ? !_heard
              ? ('Listen to $who', null)
              : !sangIt
              ? ('Now sing it the same way', null)
              : (used == 0 ? 'Which song is it?' : 'Not $last', used == 0 ? '${Ulta.chances} chances' : 'Last chance')
        : got
        ? ('You got it!', '1 point')
        : one == null
        ? (busy.isEmpty ? 'One moment' : 'They are guessing', null)
        : ((_g['copies'] as Map).containsKey(busy.first) ? '$one is guessing' : '$one is listening', null);
    // The singer follows whoever moved last.
    final near = busy.where((s) => (_g['copies'] as Map).containsKey(s)).lastOrNull ?? busy.firstOrNull;
    return Column(
      children: [
        const SizedBox(height: 4),
        Status(text, sub: sub),
        const SizedBox(height: 10),
        // Two players see each other big anyway.
        if (step == 'guess' && widget.m.seats.length > 2) _others(),
        const SizedBox(height: 10),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  if (_over) ...[
                    if (_sent ?? _song ?? _back case final s?) _card(s, who, back: s == _back),
                    if (_flip case final f?) _card(f, 'Your try'),
                    for (final MapEntry(:key, :value) in _tries.entries)
                      if (value.$2 case final t?) _card(t, [nameOf(room, key), ?(_g['last'] as Map)[key]].join(': ')),
                  ] else if (singing)
                    ..._sing()
                  else if (asking) ...[
                    if (_back case final b?)
                      _card(b, who)
                    else if (_failed)
                      Pill('Get the tape again', icon: SolarIconsBold.restart, wide: false, color: C.paper, onTap: _fetch)
                    else
                      const Padding(
                        padding: EdgeInsets.all(22),
                        child: CircularProgressIndicator(strokeWidth: 3, color: C.ink),
                      ),
                    if (_heard) ..._try(),
                  ] else if (near != null) ...[
                    Buddy(room.player(near)?.look ?? const [0, 0, 0, 0, 0], size: 170, mood: step == 'sing' ? Mood.cheer : Mood.think, disc: false),
                    const SizedBox(height: 14),
                    const _Live(size: Size(190, 44)),
                    if (_mine) ...[
                      const SizedBox(height: 16),
                      if (_tries[near]?.$2 case final t?) _card(t, 'Try of ${nameOf(room, near)}'),
                      if ((_g['last'] as Map)[near] case final String guess) ...[
                        const SizedBox(height: 6),
                        Text('$guess?', textAlign: TextAlign.center, style: T.display(26)),
                        // Only spelled wrong: the singer can let it count.
                        if (!(room.player(near)?.isBot ?? true)) ...[
                          const SizedBox(height: 10),
                          Pill('Right!', icon: SolarIconsBold.checkCircle, small: true, wide: false, color: C.green, onTap: () => room.act({'yes': near})),
                        ],
                      ],
                    ],
                  ],
                  // Room for the floating button.
                  const SizedBox(height: 60),
                ],
              ),
            ),
          ),
        ),
        if (asking && _heard && sangIt) _answerBar(),
      ],
    );
  }

  int _used(String id) => (_g['used'] as Map)[id] as int? ?? 0;

  /// Named it, gave up, or used every chance.
  bool _did(String id) => (_g['right'] as List).contains(id) || (_g['out'] as List).contains(id) || _used(id) >= Ulta.chances;

  /// How far everyone is, one small chip each.
  Widget _others() {
    final small = T.body(14.5, weight: 620, height: 1.1);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        for (final id in widget.m.seats)
          if (id != widget.room.me.id && id != _by)
            Container(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              decoration: BoxDecoration(color: const Color(0xB3FFFFFF), borderRadius: BorderRadius.circular(22)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Buddy(widget.room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: 32, alive: false),
                  const SizedBox(width: 8),
                  if ((_g['right'] as List).contains(id)) ...[
                    const Icon(SolarIconsBold.checkCircle, size: 18, color: C.green),
                    const SizedBox(width: 5),
                    Text('Got it', style: small),
                  ] else if (_over || _did(id))
                    Text('Missed it', style: small)
                  else ...[
                    const _Live(size: Size(28, 16)),
                    const SizedBox(width: 7),
                    Text((_g['copies'] as Map).containsKey(id) ? 'Guessing' : 'Listening', style: small),
                  ],
                ],
              ),
            ),
      ],
    );
  }

  /// First: record, listen both ways, name it, send it.
  List<Widget> _sing() => [
    _deck(124, 'Tap and sing'),
    if (_take != null) ...[
      const SizedBox(height: 14),
      _field(_title, 'Name of the song', 40, _send),
      const SizedBox(height: 12),
      Pill('Send', icon: SolarIconsBold.plain2, onTap: _send),
    ],
  ];

  /// Then, once the tape was heard: sing the same sound, play that in reverse, and hear the song in it.
  List<Widget> _try() => [
    const SizedBox(height: 14),
    _deck(108, 'Tap and sing'),
    const SizedBox(height: 12),
    Pill('Give up', small: true, wide: false, color: C.paper, onTap: () => widget.room.act({'out': true})),
  ];

  /// Record in the middle, your own take on the left, the same in reverse on the right. The same three
  /// for the own song and for the copy.
  Widget _deck(double size, String idle) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _own(size, _take, 'Play', C.ink),
      SizedBox(
        width: 140,
        child: MicButton(longest: _longest, size: size, idle: _take == null ? idle : 'Again', onTake: _took),
      ),
      _own(size, _flip, 'Reverse', C.pink, flip: true),
    ],
  );

  Widget _own(double size, _Tape? t, String label, Color color, {bool flip = false}) {
    final on = t != null && _playing == t;
    return Tap(
      sound: null,
      label: on ? 'Stop playing' : '$label your recording',
      onTap: () => t == null ? nope('Record something first') : _play(t),
      child: AnimatedOpacity(
        duration: Ease.base,
        opacity: t == null ? .35 : 1,
        child: SizedBox(
          width: 72,
          child: Column(
            children: [
              SizedBox(height: (size - 60) / 2),
              SizedBox.square(
                dimension: 60,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      child: Transform.flip(
                        flipX: flip && !on,
                        child: Icon(on ? SolarIconsBold.stop : SolarIconsBold.play, size: 22, color: C.paper),
                      ),
                    ),
                    if (on)
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: _head,
                          builder: (_, _) => CircularProgressIndicator(value: _head.value, strokeWidth: 3, strokeCap: StrokeCap.round, color: color),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(label, style: T.body(15, weight: 600)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _answerBar() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        Expanded(child: _field(_guess, 'Type the song', 60, _say)),
        const SizedBox(width: 8),
        Dot(SolarIconsBold.plain2, 'Send the guess', size: 48, bg: C.ink, fg: C.paper, onTap: _say),
      ],
    ),
  );

  Widget _field(TextEditingController c, String hint, int most, VoidCallback done) => TextField(
    controller: c,
    maxLength: most,
    textCapitalization: TextCapitalization.sentences,
    textInputAction: TextInputAction.send,
    onEditingComplete: done,
    style: T.body(17, weight: 580),
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: T.body(17, color: C.dim),
      counterText: '',
      filled: true,
      fillColor: const Color(0xE6FFFFFF),
      isDense: true,
      contentPadding: const EdgeInsets.fromLTRB(18, 14, 18, 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
    ),
  );

  Widget _card(_Tape t, String label, {bool back = true}) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Tap(
      sound: null,
      scale: .98,
      label: '${_playing == t ? 'Stop' : 'Play'}: $label',
      onTap: () => _play(t),
      child: Container(
        height: 70,
        padding: const EdgeInsets.fromLTRB(10, 0, 16, 0),
        decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(26)),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(color: back ? C.pink : C.ink, shape: BoxShape.circle),
              child: Icon(_playing == t ? SolarIconsBold.stop : (back ? SolarIconsBold.rewindBack : SolarIconsBold.play), size: 22, color: C.paper),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body(13.5, weight: 640, color: C.dim, height: 1.1),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 26,
                    width: double.infinity,
                    child: CustomPaint(painter: _Bars(t.bars, _playing == t ? _head : null, back ? C.pink : C.ink)),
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

/// A wave that keeps moving: someone sings or listens on another phone.
class _Live extends StatefulWidget {
  const _Live({required this.size});
  final Size size;
  @override
  State<_Live> createState() => _LiveState();
}

class _LiveState extends State<_Live> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600), value: .2);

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
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: widget.size, painter: _Wave(_c)),
  );
}

class _Wave extends CustomPainter {
  _Wave(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas c, Size s) {
    final n = s.width ~/ 7,
        p = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4
          ..color = C.pink;
    for (var i = 0; i < n; i++) {
      // Whole turns per loop, so it joins up with itself.
      final v = (sin(t.value * 2 * pi + i * .8) + sin(t.value * 6 * pi + i * 1.9)) / 4 + .5;
      final h = max(4.0, v * s.height) / 2 - 2, x = (i + .5) * s.width / n;
      c.drawLine(Offset(x, s.height / 2 - h), Offset(x, s.height / 2 + h), p);
    }
  }

  @override
  bool shouldRepaint(_Wave old) => old.t != t;
}

/// The shape of a sound. What has been played is full colour.
class _Bars extends CustomPainter {
  _Bars(this.bars, this.head, this.color) : super(repaint: head);
  final List<double> bars;
  final Animation<double>? head;
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    final step = s.width / bars.length, p = Paint()..strokeCap = StrokeCap.round, at = head?.value ?? 0;
    p.strokeWidth = min(4, step * .55);
    for (final (i, v) in bars.indexed) {
      final h = max(3.0, v * s.height) / 2, x = (i + .5) * step;
      p.color = color.withValues(alpha: (i + .5) / bars.length <= at ? 1 : .28);
      c.drawLine(Offset(x, s.height / 2 - h + 1), Offset(x, s.height / 2 + h - 1), p);
    }
  }

  @override
  bool shouldRepaint(_Bars o) => o.head != head || o.bars != bars || o.color != color;
}
