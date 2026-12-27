import 'game.dart';

/// Everyone hides a number, then takes turns to crack the next player's.
/// With two people that is simply each other's.
class Guess extends Game {
  Guess(super.seats, super.rng, {required this.max});

  static const hideMs = 20000, turnMs = 15000;
  final int max;
  final Map<String, int> secrets = {};

  /// Exclusive bounds everyone knows, for each hidden number.
  final Map<String, (int, int)> _range = {};
  String step = 'hide';
  int turn = 0;

  /// [player, number, -1 secret is lower | 0 hit | 1 secret is higher, whose number]
  final List<List<Object>> tries = [];

  String target(String pid) => seats[(seats.indexOf(pid) + 1) % seats.length];
  (int, int) range(String whose) => _range[whose] ?? (0, max + 1);

  @override
  void start(int now) => timer(now, hideMs);

  @override
  Json view(String pid) {
    final playing = seats.contains(pid), at = target(seats[turn]), aim = playing ? target(pid) : at;
    final (low, high) = range(aim);
    return {
      'step': step,
      'max': max,
      'set': [...secrets.keys],
      // Only ever your own.
      'mine': secrets[pid],
      'aim': aim,
      'low': low,
      'high': high,
      if (step == 'guess') ...{'turn': seats[turn], 'at': at},
      'tries': tries,
      // Only a cracked number: a match can also end because people left.
      if (winners != null && tries.isNotEmpty && tries.last[2] == 0) 'secret': secrets[tries.last[3]],
    };
  }

  @override
  String? act(String pid, Json a, int now) {
    final n = intOf(a['n']);
    if (n == null || n < 1 || n > max) return 'Pick a number from 1 to $max';
    if (step == 'hide') {
      if (secrets.containsKey(pid)) return 'Your number is hidden already';
      secrets[pid] = n;
      _begin(now);
      return null;
    }
    if (pid != seats[turn]) return 'Not your turn yet';
    final at = target(pid), secret = secrets[at]!;
    final (low, high) = range(at);
    if (n <= low || n >= high) return 'It is between ${low + 1} and ${high - 1}';
    tries.add([pid, n, (secret - n).sign, at]);
    if (n == secret) {
      finish([pid]);
      return null;
    }
    _range[at] = n < secret ? (n, high) : (low, n);
    turn = (turn + 1) % seats.length;
    timer(now, turnMs);
    return null;
  }

  void _begin(int now) {
    if (step != 'hide' || !seats.every(secrets.containsKey)) return;
    step = 'guess';
    timer(now, turnMs);
  }

  @override
  void timeout(int now) {
    if (step == 'hide') {
      for (final s in seats) {
        secrets[s] ??= rng.nextInt(max) + 1;
      }
      return _begin(now);
    }
    final (low, high) = range(target(seats[turn]));
    act(seats[turn], {'n': low + 1 + rng.nextInt(high - low - 1)}, now);
  }

  @override
  Json? bot(String pid, int level) {
    if (step == 'hide') return secrets.containsKey(pid) ? null : {'n': rng.nextInt(max) + 1};
    if (pid != seats[turn]) return null;
    final (low, high) = range(target(pid));
    final gap = high - low - 1;
    // Easy guesses anywhere, hard stays near the middle.
    final spread = (gap * const [.5, .3, .12][level]).floor();
    final n = (low + high) ~/ 2 + (spread == 0 ? 0 : rng.nextInt(spread * 2 + 1) - spread);
    return {'n': n.clamp(low + 1, high - 1)};
  }

  @override
  void remove(String pid, int now) {
    final i = seats.indexOf(pid);
    if (i < 0) return;
    seats.removeAt(i);
    secrets.remove(pid);
    if (i < turn) turn--;
    turn %= seats.length;
    if (deadline == null) return;
    step == 'hide' ? _begin(now) : timer(now, turnMs);
  }
}
