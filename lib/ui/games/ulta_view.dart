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
  final _guess = TextEditingController();
  _Tape? _playing;

  /// What came from the other side. Only ever in reverse, so there is nothing else to play.
  _Tape? _back;

  /// The newest recording of this phone, first the own song, later the try to sing the tape, and the same in reverse.
  _Tape? _take, _flip;
  Wav? _raw;

  bool _fetching = false, _failed = false;

  /// Files made here, gone when the round is.
  final _files = <File>[];
  _Tape _tape(Wav w) {
    final f = File('${Directory.systemTemp.path}/ulta_${randomId(6)}.wav')..writeAsBytesSync(w.bytes);
    _files.add(f);
    return _Tape(f.path, w.length, w.bars(_Tape._count));
  }

  Json get _g => widget.m.g!;

  /// Whose song this phone has to name. Null for those who watch.
  String? get _of => _g['of'] as String?;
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
    _guess.dispose();
    if (_playing != null) Sound.hush();
    for (final f in _files) {
      f.deleteSync();
    }
    super.dispose();
  }

  void _sync(Json? was) {
    if (was?['step'] == 'sing' && _g['step'] == 'guess') {
      // The tapes changed hands: a clean recorder for the copy.
      _stop();
      _take = _flip = _raw = null;
    }
    if (_g['step'] == 'guess' && _of != null && _back == null) unawaited(_fetch());
  }

  Future<void> _fetch() async {
    final key = _g['tape'] as String?;
    if (key == null || _fetching) return;
    _fetching = true;
    final wav = await _load(_of!, key);
    _fetching = false;
    if (!mounted) return;
    setState(() {
      _failed = wav == null;
      if (wav == null) return;
      _back = _tape(wav);
    });
  }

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

  void _ended(_Tape t) => setState(() => _playing = null);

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
      // Drawn as it was sung and played from its end, so the two waves can be compared.
      final back = _tape(Wav.parse(w.reversed())!);
      _flip = _Tape(back.path, back.length, _take!.bars);
    });
  }

  void _send() {
    _stop();
    widget.room.act({'tape': SoundPost.now?.keepTape(_raw!.reversed())});
  }

  void _say() {
    if (_guess.text.trim().isEmpty) return;
    widget.room.act({'guess': _guess.text});
    _guess.clear();
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room, me = room.me.id, step = _g['step'], who = _of == null ? null : nameOf(room, _of!);
    final right = (_g['right'] as List).cast<String>(), got = right.contains(me), out = (_g['out'] as List).contains(me);
    final singing = step == 'sing' && !_over && _in && !_did(me);
    final asking = step == 'guess' && !_over && _in && _of != null && !_did(me);
    final last = _last(me);
    final checking = asking && last != null && last.$2 == null, closing = _g['closing'] == true;
    // Those the others wait for.
    final busy = widget.m.seats.where((s) => s != me && !_did(s)).toList();
    final waits = busy.length == 1 ? '${nameOf(room, busy.first)} is' : 'They are';
    final (String text, String? sub) = _over
        ? (got ? 'You got it!' : (_of == null ? 'Round over' : 'Not this time'), null)
        : singing
        ? (_take == null ? ('Sing a song', 'Up to ${_longest.inSeconds} seconds') : ('Hear your rewind, then send', null))
        : checking
        ? ('$who is checking', '${last.$1}?')
        : asking
        ? (last == null ? 'Which song did $who sing?' : 'Not ${last.$1}', last == null ? '${Ulta.chances} chances' : 'Last chance')
        : (
            got
                ? 'You got it!'
                : out
                ? 'You gave up'
                : (busy.isEmpty ? 'One moment' : '$waits ${step == 'sing' ? 'singing' : 'guessing'}'),
            null,
          );
    return Column(
      children: [
        const SizedBox(height: 4),
        Status(text, sub: sub),
        const SizedBox(height: 10),
        // Waiting for a single friend shows that friend big below.
        if (singing || asking || _over || widget.m.seats.length > 2) _others(),
        if (_judge case final id?) _verdict(id),
        const SizedBox(height: 10),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  if (_over) ...[
                    if (_back case final b?) _card(b, 'Rewind of $who'),
                  ] else if (singing)
                    ..._sing()
                  else if (asking) ...[
                    if (_back case final b?)
                      _card(b, 'Rewind of $who')
                    else if (_failed)
                      Pill('Get the tape again', icon: SolarIconsBold.restart, wide: false, color: C.paper, onTap: _fetch)
                    else
                      const Padding(
                        padding: EdgeInsets.all(22),
                        child: CircularProgressIndicator(strokeWidth: 3, color: C.ink),
                      ),
                    _try(),
                  ] else if (busy.isNotEmpty) ...[
                    Buddy(room.player(busy.first)?.look ?? const [0, 0, 0, 0, 0], size: 170, mood: step == 'sing' ? Mood.cheer : Mood.think, disc: false),
                    const SizedBox(height: 14),
                    const _Live(size: Size(190, 44)),
                  ],
                  // Room for the floating button.
                  const SizedBox(height: 60),
                ],
              ),
            ),
          ),
        ),
        if (asking && !checking && !closing) _answerBar(),
      ],
    );
  }

  /// The newest guess of a player, and whether it was right. Null while the singer thinks.
  (String, bool?)? _last(String id) => switch ((_g['last'] as Map)[id]) {
    [final String text, final bool? right] => (text, right),
    _ => null,
  };

  /// Done with this step: sent the song, or named it, or gave up.
  bool _did(String id) => _g['step'] == 'sing'
      ? (_g['sent'] as List).contains(id)
      : !(_g['players'] as List).contains(id) ||
            (_g['right'] as List).contains(id) ||
            (_g['out'] as List).contains(id) ||
            (((_g['used'] as Map)[id] as int? ?? 0) >= Ulta.chances && _last(id)?.$2 != null);

  /// What the others are doing right now, one small chip each.
  Widget _others() {
    final m = widget.m, me = widget.room.me.id, sing = _g['step'] == 'sing';
    final small = T.body(14.5, weight: 620, height: 1.1);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        for (final id in m.seats)
          if (id != me && id != _judge && (sing || (_g['players'] as List).contains(id)))
            Container(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              decoration: BoxDecoration(color: const Color(0xB3FFFFFF), borderRadius: BorderRadius.circular(22)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Buddy(widget.room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: 32, alive: false),
                  const SizedBox(width: 8),
                  if (sing && _did(id) || (_g['right'] as List).contains(id)) ...[
                    const Icon(SolarIconsBold.checkCircle, size: 18, color: C.green),
                    const SizedBox(width: 5),
                    Text(sing ? 'Sent' : 'Got it', style: small),
                  ] else if (_over || _did(id))
                    Text('Missed it', style: small)
                  else ...[
                    const _Live(size: Size(28, 16)),
                    const SizedBox(width: 7),
                    if (_last(id) case (final text, _)?)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text('$text?', maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                      )
                    else
                      Text(sing ? 'Singing' : 'Guessing', style: small),
                  ],
                ],
              ),
            ),
      ],
    );
  }

  /// Whoever waits for my answer: I alone know what I sang.
  String? get _judge {
    if (_over || _g['step'] != 'guess') return null;
    final all = (_g['players'] as List).cast<String>(), me = all.indexOf(widget.room.me.id);
    if (me < 0) return null;
    final id = all[(me - 1 + all.length) % all.length], last = _last(id);
    return last != null && last.$2 == null ? id : null;
  }

  /// Their guess about my song, and my yes or no.
  Widget _verdict(String id) => Rise(
    child: Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(color: C.paper, borderRadius: BorderRadius.circular(26)),
      child: Column(
        children: [
          Row(
            children: [
              Buddy(widget.room.player(id)?.look ?? const [0, 0, 0, 0, 0], size: 46, alive: false),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${nameOf(widget.room, id)} says you sang', style: T.body(14.5, color: C.dim)),
                    Text('${_last(id)!.$1}?', maxLines: 2, overflow: TextOverflow.ellipsis, style: T.display(22)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Pill('Wrong', small: true, color: C.mist, onTap: () => widget.room.act({'ok': false})),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Pill('Right', small: true, icon: SolarIconsBold.checkCircle, color: C.green, onTap: () => widget.room.act({'ok': true})),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  /// First: record, hear it in reverse, send that. The original stays on this phone.
  List<Widget> _sing() => [
    _deck(124, 'Tap and sing'),
    if (_take != null) ...[const SizedBox(height: 20), Pill('Send the rewind', icon: SolarIconsBold.plain2, onTap: _send)],
  ];

  /// Under the tape, the own two tools: sing the same sound, and play that in reverse. The own wave lies
  /// under the other one, so a good copy looks like it too.
  Widget _try() => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
    decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(26)),
    child: Column(
      children: [
        SizedBox(
          height: 26,
          width: double.infinity,
          child: _take == null
              ? Center(
                  child: Text('Sing it like you hear it', style: T.body(15, weight: 600, color: C.dim)),
                )
              : Padding(
                  // Right under the wave of the tape.
                  padding: const EdgeInsets.only(left: 56),
                  child: CustomPaint(painter: _Bars(_take!.bars, _playing == _flip ? _head : null, C.coral, rewinds: true)),
                ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 140,
              child: MicButton(longest: _longest, size: 84, idle: _take == null ? 'Try' : 'Try again', onTake: _took),
            ),
            _own(84, _flip, 'Play rewind', C.pink, flip: true, width: 100),
          ],
        ),
      ],
    ),
  );

  /// The own song: record in the middle, play it on the left, in reverse on the right.
  Widget _deck(double size, String idle) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _own(size, _take, 'Play', C.ink),
      SizedBox(
        width: 140,
        child: MicButton(longest: _longest, size: size, idle: _take == null ? idle : 'Again', onTake: _took),
      ),
      _own(size, _flip, 'Rewind', C.pink, flip: true),
    ],
  );

  Widget _own(double size, _Tape? t, String label, Color color, {bool flip = false, double width = 72}) {
    final on = t != null && _playing == t;
    return Tap(
      sound: null,
      label: on ? 'Stop playing' : '$label, your recording',
      onTap: () => t == null ? nope('Sing first') : _play(t),
      child: AnimatedOpacity(
        duration: Ease.base,
        opacity: t == null ? .35 : 1,
        child: SizedBox(
          width: width,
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
  _Bars(this.bars, this.head, this.color, {this.rewinds = false}) : super(repaint: head);
  final List<double> bars;
  final Animation<double>? head;
  final Color color;

  /// Played from the end to the start.
  final bool rewinds;

  @override
  void paint(Canvas c, Size s) {
    final step = s.width / bars.length, p = Paint()..strokeCap = StrokeCap.round, at = head?.value ?? 0;
    p.strokeWidth = min(4, step * .55);
    for (final (i, v) in bars.indexed) {
      final h = max(3.0, v * s.height) / 2, x = (i + .5) * step;
      final when = (i + .5) / bars.length, heard = rewinds ? 1 - when <= at : when <= at;
      p.color = color.withValues(alpha: heard ? 1 : .28);
      c.drawLine(Offset(x, s.height / 2 - h + 1), Offset(x, s.height / 2 + h - 1), p);
    }
  }

  @override
  bool shouldRepaint(_Bars o) => o.head != head || o.bars != bars || o.color != color;
}
