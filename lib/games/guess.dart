import 'game.dart';

class Guess extends Game {
  Guess(super.seats, super.rng, {required this.max}) : secret = rng.nextInt(max) + 1, high = max + 1;

  static const turnMs = 15000;
  final int max, secret;

  /// Exclusive bounds everyone knows.
  int low = 0, high;
  int turn = 0;

  /// [player, number, -1 secret is lower | 0 hit | 1 secret is higher]
  final List<List<Object>> tries = [];

  @override
  void start(int now) => timer(now, turnMs);

  @override
  Json view(String pid) => {
    'low': low,
    'high': high,
    'max': max,
    'turn': seats[turn],
    'tries': tries,
    if (winners != null) 'secret': secret,
  };

  @override
  String? act(String pid, Json a, int now) {
    if (pid != seats[turn]) return 'Not your turn yet';
    final n = intOf(a['n']);
    if (n == null || n < 1 || n > max) return 'Pick a number from 1 to $max';
    if (n <= low || n >= high) return 'It is between ${low + 1} and ${high - 1}';
    tries.add([pid, n, (secret - n).sign]);
    if (n == secret) {
      finish([pid]);
      return null;
    }
    n < secret ? low = n : high = n;
    turn = (turn + 1) % seats.length;
    timer(now, turnMs);
    return null;
  }

  @override
  void timeout(int now) => act(seats[turn], {'n': low + 1 + rng.nextInt(high - low - 1)}, now);

  @override
  Json? bot(String pid, int level) {
    if (pid != seats[turn]) return null;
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
    if (i < turn) turn--;
    turn %= seats.length;
    if (deadline != null) timer(now, turnMs);
  }
}
