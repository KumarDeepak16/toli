import 'dart:math';

import 'game.dart';

/// One player sings a song. The others hear it in reverse, sing that sound, hear their own try in
/// reverse and have two chances to name the song. Everyone who does gets the point. The next round
/// someone else sings.
///
/// Only a reversed tape leaves the singer's phone, and only its key passes through here. The title
/// stays with the host until the round is over.
class Ulta extends Game {
  Ulta(super.seats, super.rng, {required this.secs, this.bots = const {}}) : singer = seats.first;

  static const singMs = 90000, lastMs = 25000, chances = 2;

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

  /// Who sang the sound back, and the tape of that try, already turned around. Only the singer hears it.
  /// Empty for a CPU.
  final Map<String, String> copies = {};
  final Map<String, List<String>> guesses = {};
  final Set<String> out = {};
  final List<String> right = [];

  @override
  void start(int now) => timer(now, singMs);

  @override
  Json view(String pid) => {
    'step': step,
    'by': singer,
    if (step == 'sing') 'turn': singer,
    'tape': tape,
    'clip': clip,
    'copies': {for (final MapEntry(:key, :value) in copies.entries) key: pid == singer ? value : ''},
    'right': right,
    'out': [...out],
    'used': {for (final MapEntry(:key, :value) in guesses.entries) key: value.length},
    // A right answer would tell it to those who still guess.
    'last': {
      for (final MapEntry(:key, :value) in guesses.entries)
        if (winners != null || pid == singer || pid == key || !right.contains(key)) key: value.last,
    },
    if (winners != null || pid == singer || right.contains(pid)) 'title': title,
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
      timer(now, secs * 1000);
      return null;
    }
    if (pid == singer) {
      // A guess that was only spelled wrong may count.
      final who = a['yes'];
      if (who is! String || !guesses.containsKey(who) || _done(who)) return 'Tap the right answer';
      _got(who, now);
      return null;
    }
    if (_done(pid)) return right.contains(pid) ? 'You have it already' : 'No chances left';
    if (a['out'] == true) {
      out.add(pid);
      _check();
      return null;
    }
    if (a['copy'] case final Object key) {
      if (bots.containsKey(pid)) {
        copies[pid] = '';
      } else if (key is String && _key.hasMatch(key)) {
        copies[pid] = key;
      } else {
        return 'Record it first';
      }
      return null;
    }
    if (!copies.containsKey(pid)) return 'Sing it back first';
    final text = _text(a['guess'], 60);
    if (text == null) return 'Write your guess';
    (guesses[pid] ??= []).add(text);
    if (same(text, title!)) {
      _got(pid, now);
    } else {
      _check();
    }
    return null;
  }

  bool _done(String s) => out.contains(s) || right.contains(s) || (guesses[s]?.length ?? 0) >= chances;

  void _got(String pid, int now) {
    right.add(pid);
    _check();
    // The others get a last call. A CPU never hurries people.
    if (winners == null && !bots.containsKey(pid)) timer(now, min(lastMs, (deadline ?? now) - now));
  }

  void _check() {
    if (seats.every((s) => s == singer || _done(s))) finish([...right]);
  }

  @override
  void timeout(int now) => finish([...right]);

  @override
  Json? bot(String pid, int level) {
    if (step == 'sing') return pid == singer ? const {'clip': true} : null;
    if (pid == singer || _done(pid)) return null;
    if (!copies.containsKey(pid)) return const {'copy': true};
    final knows = rng.nextDouble() < const [.2, .4, .6][level.clamp(0, 2)];
    return {'guess': knows ? title : clips[rng.nextInt(clips.length)].$2};
  }

  @override
  void remove(String pid, int now) {
    seats.remove(pid);
    right.remove(pid);
    if (winners != null) return;
    pid == singer ? finish([]) : _check();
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
