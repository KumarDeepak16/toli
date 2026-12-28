import 'dart:math';

import 'game.dart';

/// Everyone sings something and sends it, all at once. Then each one gets the tape of the next player,
/// only ever in reverse, sings that sound, hears the own try in reverse, and has two chances to say
/// which song it is. The singer alone knows, so the singer says right or wrong. Right is one point.
///
/// Only reversed tapes leave a phone, and only their keys pass through here. The original stays with
/// its singer. For people only: a CPU can neither sing nor hear.
class Ulta extends Game {
  Ulta(super.seats, super.rng, {required this.secs});

  static const singMs = 90000, lastMs = 25000, judgeMs = 15000, chances = 2;

  final int secs;
  String step = 'sing';

  /// Who sent something, and the key of the tape.
  final Map<String, String> tapes = {};

  /// Those who sent, in order, fixed when guessing starts. Each one guesses the next.
  List<String> players = [];

  /// What everyone said. Null until the singer answers.
  final Map<String, List<({String text, bool? right})>> guesses = {};
  final Set<String> out = {};
  final List<String> right = [];

  /// Time is up, only answers are still waited for.
  bool closing = false;

  /// Whose song [pid] has to name.
  String? target(String pid) {
    final i = players.indexOf(pid);
    return i < 0 ? null : players[(i + 1) % players.length];
  }

  bool _open(String pid) => guesses[pid]?.lastOrNull != null && guesses[pid]!.last.right == null;

  @override
  void start(int now) => timer(now, singMs);

  @override
  Json view(String pid) => {
    'step': step,
    'sent': [...tapes.keys],
    'players': players,
    'of': target(pid),
    'tape': tapes[target(pid)],
    'right': right,
    'out': [...out],
    'late': closing,
    'used': {for (final MapEntry(:key, :value) in guesses.entries) key: value.length},
    'last': {
      for (final MapEntry(:key, :value) in guesses.entries) key: [value.last.text, value.last.right],
    },
  };

  static final _key = RegExp(r'^tape-[0-9a-f]{32}$');

  @override
  String? act(String pid, Json a, int now) {
    if (step == 'sing') {
      if (tapes.containsKey(pid)) return 'Yours is on its way';
      final key = a['tape'];
      if (key is! String || !_key.hasMatch(key)) return 'Record it first';
      tapes[pid] = key;
      if (seats.every(tapes.containsKey)) _swap(now);
      return null;
    }
    if (!players.contains(pid)) return 'You are watching this one';
    if (a['ok'] case final bool ok) {
      final who = players.where((s) => target(s) == pid && _open(s)).firstOrNull;
      if (who == null) return 'Nothing to answer yet';
      _answer(who, ok);
      if (!_check() && ok) timer(now, min(lastMs, (deadline ?? now) - now));
      return null;
    }
    if (_done(pid)) return right.contains(pid) ? 'You have it already' : 'No chances left';
    if (_open(pid)) return 'Wait for the answer';
    if (closing) return 'Time is up';
    if (a['out'] == true) {
      out.add(pid);
      _check();
      return null;
    }
    final v = a['guess'], text = v is String ? v.trim().replaceAll(RegExp(r'\s+'), ' ') : '';
    if (text.isEmpty || text.length > 60) return 'Write your guess';
    (guesses[pid] ??= []).add((text: text, right: null));
    return null;
  }

  void _answer(String who, bool ok) {
    guesses[who]!.last = (text: guesses[who]!.last.text, right: ok);
    if (ok) right.add(who);
  }

  /// The tapes change hands. One song alone wins, none is a draw.
  void _swap(int now) {
    players = seats.where(tapes.containsKey).toList();
    if (players.length < 2) return finish([...players]);
    step = 'guess';
    timer(now, secs * 1000);
  }

  /// Nobody can say right or wrong once the singer has left.
  bool _done(String s) =>
      !seats.contains(s) || out.contains(s) || right.contains(s) || !seats.contains(target(s)) || (!_open(s) && (guesses[s]?.length ?? 0) >= chances);

  /// Over when nobody is left to guess.
  bool _check() {
    if (!players.every(_done)) return false;
    finish([...right]);
    return true;
  }

  @override
  void timeout(int now) {
    if (step == 'sing') return _swap(now);
    final open = players.where((s) => !_done(s) && _open(s)).toList();
    if (open.isNotEmpty && !closing) {
      closing = true;
      return timer(now, judgeMs);
    }
    // A singer who never answers gives the point away.
    for (final s in open) {
      _answer(s, true);
    }
    finish([...right]);
  }

  @override
  Json? bot(String pid, int level) => null;

  @override
  void remove(String pid, int now) {
    seats.remove(pid);
    right.remove(pid);
    if (winners != null) return;
    if (step == 'guess') {
      _check();
    } else {
      tapes.remove(pid);
      if (seats.every(tapes.containsKey)) _swap(now);
    }
  }
}
