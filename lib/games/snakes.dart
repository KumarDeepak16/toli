import 'dart:math';

import 'game.dart';

/// Snakes and ladders on squares 1 to 100. Snakes and ladders lie somewhere else every round.
///
/// As in Ludo, the host paces every throw, walk, bite and climb, so all phones show the same moment.
class Snakes extends Game {
  Snakes(super.seats, super.rng) {
    for (final s in seats) {
      at[s] = 0;
    }
    final (a, b) = lay(rng);
    snakes = a;
    ladders = b;
  }

  static const top = 100, side = 10;
  static const turnMs = 15000, rollMs = 1260, hopMs = 170, biteMs = 1900, climbMs = 1150, restMs = 220;

  /// Head to tail, and foot to top.
  late final Map<int, int> snakes, ladders;

  /// The square of each player. 0 is beside the board, until a 1 or a 6 lets them in.
  final Map<String, int> at = {};
  String step = 'roll';
  int turn = 0, sixes = 0, rolls = 0, moves = 0;
  int? die;

  /// The last throw led nowhere: `out` when it did not let them in, `six` for a third six, `far`
  /// when it was too much for the end.
  String? stuck;
  Json? last;
  void Function(int now)? _next;

  /// Column and row of a square, from the bottom left. Every second row runs back.
  static (int, int) spot(int n) {
    final row = (n - 1) ~/ side, i = (n - 1) % side;
    return (row.isEven ? i : side - 1 - i, row);
  }

  static bool _cross((int, int) a, (int, int) b) {
    double turn((int, int) p, (int, int) q, (int, int) r) => ((q.$1 - p.$1) * (r.$2 - p.$2) - (q.$2 - p.$2) * (r.$1 - p.$1)).toDouble();
    final p = spot(a.$1), q = spot(a.$2), r = spot(b.$1), s = spot(b.$2);
    return turn(p, q, r) * turn(p, q, s) <= 0 && turn(r, s, p) * turn(r, s, q) <= 0;
  }

  /// A new board: a long snake right before the end, seven more and eight ladders, spread out and crossing as little as possible.
  static (Map<int, int>, Map<int, int>) lay(Random rng) {
    const kinds = [(true, 8), (false, 8)];
    final used = <int>{1, top}, all = <(int, int)>[], out = [<int, int>{}, <int, int>{}];
    for (final (k, (snake, count)) in kinds.indexed) {
      for (var i = 0; i < count; i++) {
        (int, int)? best;
        var least = 1 << 30;
        for (var t = 0; t < 60; t++) {
          // One in each part of the board, so no stretch is empty and none is a wall.
          final low = snake ? 22 + i * 11 : 2 + i * 10, last = snake && i == 7;
          final from = last ? top - 1 : min(top - 2, low + rng.nextInt(snake ? 11 : 10)), rows = last ? 4 + rng.nextInt(3) : 1 + rng.nextInt(snake ? 5 : 4);
          final row = (from - 1) ~/ side + (snake ? -rows : rows);
          if (row < 0 || row >= side || from >= top) continue;
          final to = row * side + 1 + rng.nextInt(side), x = spot(from).$1, x2 = spot(to).$1;
          if (used.contains(from) || used.contains(to) || (x - x2).abs() > rows + 2) continue;
          final crossed = all.where((o) => _cross(o, (from, to))).length;
          if (crossed >= least) continue;
          least = crossed;
          best = (from, to);
          if (crossed == 0) break;
        }
        if (best == null) continue;
        used.addAll([best.$1, best.$2]);
        all.add(best);
        out[k][best.$1] = best.$2;
      }
    }
    return (out[0], out[1]);
  }

  @override
  void start(int now) => _ready(now);

  void _ready(int now) {
    step = 'roll';
    timer(now, turnMs);
  }

  void _busy(int now, int ms, void Function(int now) next) {
    step = 'busy';
    _next = next;
    timer(now, ms);
  }

  void _pass(int now) {
    turn = (turn + 1) % seats.length;
    sixes = 0;
    _ready(now);
  }

  void _roll(int now) {
    die = rng.nextInt(6) + 1;
    rolls++;
    sixes = die == 6 ? sixes + 1 : 0;
    final from = at[seats[turn]]!;
    stuck = from == 0 && die != 1 && die != 6
        ? 'out'
        : sixes == 3
        ? 'six'
        : from + die! > top
        ? 'far'
        : null;
    _busy(now, rollMs + (stuck == null ? 0 : (stuck == 'out' ? 300 : 800)), stuck == null ? _move : _pass);
  }

  static int walkMs(int from, int to, int end) => (to - from) * hopMs + (end < to ? biteMs : (end > to ? climbMs : 0)) + restMs;

  void _move(int now) {
    final p = seats[turn], from = at[p]!, to = from == 0 ? 1 : from + die!, end = snakes[to] ?? ladders[to] ?? to;
    last = {'p': p, 'from': from, 'to': to, 'end': end};
    moves++;
    at[p] = end;
    _busy(
      now,
      walkMs(from, to, end),
      end == top
          ? (_) => finish([p])
          : die == 6
          ? _ready
          : _pass,
    );
  }

  @override
  Json view(String pid) => {
    'turn': seats[turn],
    'step': step,
    'at': at,
    'die': die,
    'rolls': rolls,
    'moves': moves,
    'last': last,
    'stuck': stuck,
    'again': step == 'roll' && sixes > 0,
    'snakes': [
      for (final e in snakes.entries) [e.key, e.value],
    ],
    'ladders': [
      for (final e in ladders.entries) [e.key, e.value],
    ],
  };

  @override
  String? act(String pid, Json a, int now) {
    if (pid != seats[turn]) return 'Not your turn yet';
    // A second tap on the die is no mistake.
    if (step == 'busy') return null;
    if (a['roll'] != true) return 'Roll the dice first';
    _roll(now);
    return null;
  }

  @override
  void timeout(int now) => step == 'busy' ? _next!(now) : _roll(now);

  @override
  Json? bot(String pid, int level) => pid == seats[turn] && step == 'roll' ? {'roll': true} : null;

  @override
  void remove(String pid, int now) {
    final i = seats.indexOf(pid);
    if (i < 0) return;
    seats.removeAt(i);
    at.remove(pid);
    if (last?['p'] == pid) last = null;
    if (i < turn) turn--;
    if (i != turn) return;
    turn %= seats.length;
    sixes = 0;
    _ready(now);
  }
}
