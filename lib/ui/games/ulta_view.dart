import 'dart:async';
import 'dart:io';
import 'dart:math';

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

  /// The song, forwards and backwards. The others only ever get the second, and turn it around once the round is over.
  _Tape? _song, _back;

  /// What was recorded on this phone, by the singer or by someone copying the tape, and the same in reverse.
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
    if (_g['step'] == 'guess' && _back == null) unawaited(_fetch());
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

  void _heardFirst() => WidgetsBinding.instance.addPostFrameCallback((_) => mounted && !_mine && !_over ? _play(_back!) : null);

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
    _play(_flip!);
  }

  void _send() {
    if (_title.text.trim().isEmpty) return nope('Write the name of the song');
    FocusScope.of(context).unfocus();
    _stop();
    _song = _take;
    _back = _flip;
    widget.room.act({'song': _title.text, 'tape': SoundPost.now?.keepTape(_raw!.reversed())});
  }

  void _say() {
    if (_guess.text.trim().isEmpty) return;
    widget.room.act({'guess': _guess.text});
    _guess.clear();
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room, step = _g['step'], who = nameOf(room, _by);
    final out = (_g['out'] as List).contains(room.me.id), title = _g['title'] as String?;
    final got = (_g['right'] as List).contains(room.me.id), call = (_g['right'] as List).isNotEmpty;
    final asking = step == 'guess' && !_over && !_mine && _in && !out && !got;
    final guesses = (_g['guesses'] as List).cast<List>();
    final wrong = asking ? guesses.where((g) => g[0] == room.me.id).lastOrNull : null;
    final (String text, String? sub) = _over
        ? (title ?? 'No song this time', null)
        : step == 'sing'
        ? (_mine ? ('Sing something', 'Up to ${_longest.inSeconds} seconds') : ('$who is singing', null))
        : _mine
        ? ('${_guessing.length == 1 ? nameOf(room, _guessing.first) : 'They'} ${_guessing.length == 1 ? 'is' : 'are'} guessing', null)
        : asking
        ? (
            wrong != null
                ? 'Not ${wrong[1]}'
                : !_heard
                ? 'Listen'
                : _take == null
                ? 'Now sing it the same way'
                : 'Which song is it?',
            call ? 'Last call. Someone has it' : null,
          )
        : (got ? 'You got it!' : (out ? 'You gave up' : '$who sang this'), null);
    return Column(
      children: [
        const SizedBox(height: 4),
        Status(text, sub: sub),
        const SizedBox(height: 12),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  if (_over) ...[
                    if (_song ?? _back case final s?) _card(s, who, back: s == _back),
                  ] else if (step == 'sing')
                    ..._mine && _in ? _sing() : [..._face(_by, Mood.cheer)]
                  else if (_mine)
                    ..._theirs(guesses)
                  else ...[
                    if (_back case final b?)
                      _card(b, who)
                    else if (_failed)
                      Pill('Get the tape again', icon: SolarIconsBold.restart, wide: false, color: C.paper, onTap: _fetch)
                    else
                      const Padding(
                        padding: EdgeInsets.all(22),
                        child: CircularProgressIndicator(strokeWidth: 3, color: C.ink),
                      ),
                    if (asking && _heard) ..._try(),
                  ],
                  // Room for the floating button.
                  const SizedBox(height: 60),
                ],
              ),
            ),
          ),
        ),
        if (asking && (_heard || _failed)) _answerBar(),
      ],
    );
  }

  Iterable<String> get _guessing => widget.m.seats.where((s) => s != _by && !(_g['out'] as List).contains(s) && !(_g['right'] as List).contains(s));

  /// Someone busy on another phone.
  List<Widget> _face(String id, Mood mood) => [
    Buddy(widget.room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: 170, mood: mood, disc: false),
    const SizedBox(height: 14),
    const _Live(size: Size(190, 44)),
  ];

  /// What the singer sees: who is at it, and the newest guess. One that is only spelled wrong can be taken.
  List<Widget> _theirs(List<List> guesses) {
    final g = guesses.lastOrNull, by = g?[0] as String? ?? _guessing.firstOrNull;
    return [
      if (by != null) ..._face(by, g == null ? Mood.think : Mood.happy),
      if (g != null) ...[
        const SizedBox(height: 14),
        Text('${g[1]}', textAlign: TextAlign.center, style: T.display(26)),
        const SizedBox(height: 10),
        if (g[2] != true)
          Pill('Right!', icon: SolarIconsBold.checkCircle, small: true, wide: false, color: C.green, onTap: () => widget.room.act({'yes': guesses.length - 1})),
      ],
    ];
  }

  /// The singer: record, listen both ways, name it, send it.
  List<Widget> _sing() => [
    _deck(124, 'Tap and sing'),
    if (_take != null) ...[
      const SizedBox(height: 14),
      _field(_title, 'Name of the song', 40, _send),
      const SizedBox(height: 12),
      Pill('Send', icon: SolarIconsBold.plain2, onTap: _send),
    ],
  ];

  /// The others, once they heard the tape: sing the same sound, play that in reverse, and hear the song in it.
  List<Widget> _try() => [
    const SizedBox(height: 14),
    _deck(108, 'Tap and sing'),
    const SizedBox(height: 12),
    Pill('Give up', small: true, wide: false, color: C.paper, onTap: () => widget.room.act({'out': true})),
  ];

  /// Record in the middle, your own take on the left, the same in reverse on the right. The singer and
  /// those who guess get the same three.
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
