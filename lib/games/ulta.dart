import 'dart:math';

import 'game.dart';

/// One player sings, everyone else hears it backwards and names the song.
///
/// Only the backwards tape leaves the singer's phone, and only its key passes through
/// here. The title stays with the host until the round is over.
class Ulta extends Game {
  Ulta(super.seats, super.rng, {required this.secs, this.bots = const {}}) : singer = seats.first;

  static const singMs = 90000, botMs = 9000, lastMs = 20000, maxTries = 12;

  /// What a CPU "sings": clips the app ships, also backwards as `assets/rev/<n>.mp3`.
  /// File, title, length in ms.
  static const clips = [
    ('my-win-Jhukega_nahi', 'Jhukega nahi', 2300),
    ('my-win-Abhi_maza_aayega', 'Abhi maza aayega', 4500),
    ('my-win-Shabash_beta', 'Shabash beta', 2900),
    ('my-win-Pushpa_raj', 'Pushpa raj', 3500),
    ('my-safe-Piche_to_dekho', 'Piche to dekho', 5000),
    ('my-lose-Khatam_tata_bye', 'Khatam tata bye bye', 7100),
    ('my-lose-Hamko_maaro', 'Hamko maaro', 3000),
    ('my-lose-Baigan', 'Baigan', 700),
    ('my-lose-Kya_zulm_hai', 'Kya zulm hai', 3200),
    ('my-any-Oh_my_god_wow', 'Oh my god wow', 4300),
    ('my-any-Magician', 'I am a magician', 2300),
    ('my-any-Ruko_zara', 'Ruko zara sabar karo', 6100),
    ('my-any-Ek_second', 'Ek second', 2700),
    ('my-lose-Hey_prabhu', 'Hey prabhu hey hari ram', 7800),
  ];

  final int secs;
  final Map<String, int> bots;
  final String singer;
  String step = 'sing';
  String? title, tape;
  int? clip;

  /// [player, text, right]
  final List<List<Object?>> guesses = [];
  final Set<String> out = {};

  /// Who has it. The first one gives the rest a last call, then all of them win.
  final List<String> right = [];

  Iterable<String> get _guessers => seats.where((s) => s != singer);

  @override
  void start(int now) => timer(now, singMs);

  @override
  Json view(String pid) => {
    'step': step,
    'by': singer,
    if (step == 'sing') 'turn': singer,
    'tape': tape,
    'clip': clip,
    // A right answer would tell it to those who still guess.
    'guesses': [
      for (final g in guesses) g[2] == true && winners == null && pid != singer && pid != g[0] ? [g[0], null, true] : g,
    ],
    'right': right,
    'out': [...out],
    if (winners != null || pid == singer) 'title': title,
  };

  static final _key = RegExp(r'^tape-[0-9a-f]{32}$');

  static String? _text(Object? v, int most) {
    final t = v is String ? v.trim().replaceAll(RegExp(r'\s+'), ' ') : '';
    return t.isEmpty || t.length > most ? null : t;
  }

  @override
  String? act(String pid, Json a, int now) {
    if (step == 'sing') {
      if (pid != singer) return 'Wait for the tape';
      if (bots.containsKey(pid)) {
        clip = rng.nextInt(clips.length);
        title = clips[clip!].$2;
      } else {
        final name = _text(a['song'], 40), key = a['tape'];
        if (name == null) return 'Write the name of the song';
        if (key is! String || !_key.hasMatch(key)) return 'Record it first';
        title = name;
        tape = key;
      }
      step = 'guess';
      timer(now, _guessers.every(bots.containsKey) ? botMs : secs * 1000);
      return null;
    }
    if (pid == singer) {
      final i = intOf(a['yes']);
      if (i == null || i < 0 || i >= guesses.length) return 'Tap the right answer';
      if (right.contains(guesses[i][0])) return 'They have it already';
      guesses[i][2] = true;
      _got(guesses[i][0]! as String, now);
      return null;
    }
    if (out.contains(pid)) return 'You gave up this one';
    if (right.contains(pid)) return 'You have it already';
    if (a['out'] == true) {
      out.add(pid);
      _allOut();
      return null;
    }
    if (guesses.where((g) => g[0] == pid).length >= maxTries) return 'No tries left';
    final text = _text(a['guess'], 60);
    if (text == null) return 'Write your guess';
    final hit = same(text, title!);
    guesses.add([pid, text, hit]);
    if (hit) _got(pid, now);
    return null;
  }

  void _got(String pid, int now) {
    right.add(pid);
    if (_nobodyLeft) return finish([...right]);
    if (right.length == 1) timer(now, min(lastMs, (deadline ?? now) - now));
  }

  bool get _nobodyLeft => _guessers.every((s) => out.contains(s) || right.contains(s) || bots.containsKey(s));

  void _allOut() {
    if (_nobodyLeft && (out.isNotEmpty || right.isNotEmpty)) finish(right.isEmpty ? [singer] : [...right]);
  }

  @override
  void timeout(int now) {
    if (step == 'sing') return finish([]);
    if (_guessers.every(bots.containsKey)) {
      for (final b in _guessers) {
        if (rng.nextDouble() < const [.2, .45, .7][bots[b]!.clamp(0, 2)]) {
          guesses.add([b, title, true]);
          return finish([b]);
        }
      }
    }
    finish(right.isEmpty ? [singer] : [...right]);
  }

  @override
  Json? bot(String pid, int level) => step == 'sing' && pid == singer ? const {'clip': true} : null;

  @override
  void remove(String pid, int now) {
    seats.remove(pid);
    out.remove(pid);
    right.remove(pid);
    if (winners != null) return;
    pid == singer ? finish([]) : _allOut();
  }

  /// Close enough: spelling differs a lot when Hindi is written in English letters.
  static bool same(String a, String b) {
    String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '').replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
    final x = plain(a), y = plain(b);
    if (x.isEmpty || y.isEmpty) return false;
    if (x == y) return true;
    final (short, long) = x.length < y.length ? (x, y) : (y, x);
    if (short.length >= 5 && long.contains(short) && short.length * 2 >= long.length) return true;
    return short.length >= 4 && 1 - _edits(x, y) / long.length >= .72;
  }

  static int _edits(String a, String b) {
    var row = [for (var j = 0; j <= b.length; j++) j];
    for (var i = 1; i <= a.length; i++) {
      final next = [i];
      for (var j = 1; j <= b.length; j++) {
        next.add(min(min(next[j - 1], row[j]) + 1, row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)));
      }
      row = next;
    }
    return row.last;
  }
}
