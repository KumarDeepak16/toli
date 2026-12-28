import 'dart:math';

import 'game.dart';

/// Games everybody plays at the same moment, each on the own phone: Tower, 2048, HexGL and Maze.
/// The phones report their score, the host waits until all have loaded, starts them together,
/// and ends the round. The best score wins, or the first one over the line.
class Arcade extends Game {
  Arcade(super.seats, super.rng, this.kind, {this.secs = 120, this.humans = const {}, this.level = 1}) : seed = rng.nextInt(1 << 31);

  static const kinds = ['tower', '2048', 'hexgl', 'maze'];

  /// First over the line wins.
  static const races = ['hexgl', 'maze'];
  static const loadMs = 15000, countMs = 3000;

  /// A race ends at the finish, at [lap].
  static const lap = 1000;

  /// More than anyone can reach. Keeps nonsense from a broken phone out.
  static const most = 4000000;

  final String kind;
  final int secs;

  /// How big the maze is, 0 to 2. A big one takes a CPU longer.
  final int level;

  /// The same luck for everyone.
  final int seed;

  /// Who has to load the game first. CPUs do not.
  final Set<String> humans;
  final Set<String> loaded = {};
  final Map<String, int> scores = {};

  /// Finished or out, in that order.
  final List<String> done = [];

  /// load, go (three, two, one), run
  String step = 'load';

  bool get race => races.contains(kind);

  @override
  void start(int now) {
    timer(now, loadMs);
    _loaded(now);
  }

  void _loaded(int now) {
    if (step != 'load' || !seats.where(humans.contains).every(loaded.contains)) return;
    step = 'go';
    timer(now, countMs);
  }

  @override
  Json view(String pid) => {
    'step': step,
    'seed': seed,
    'scores': {for (final s in seats) s: scores[s] ?? 0},
    'done': done,
  };

  @override
  String? act(String pid, Json a, int now) {
    if (a['ready'] == true) {
      loaded.add(pid);
      _loaded(now);
      return null;
    }
    final n = intOf(a['score']);
    if (n == null || n < 0 || n > (race ? lap : most)) return 'That score makes no sense';
    // A last number that arrives after the end is no mistake.
    if (step != 'run' || done.contains(pid)) return null;
    // Someone who came back starts again from nothing, but keeps what they had.
    scores[pid] = max(scores[pid] ?? 0, n);
    if (a['over'] == true) {
      done.add(pid);
      if (race && n == lap) finish([pid]);
    }
    _judge();
    return null;
  }

  void _judge() {
    if (winners != null || step != 'run') return;
    final left = [
      for (final s in seats)
        if (!done.contains(s)) s,
    ];
    if (left.isEmpty) return _best();
    // The last one standing need not go on once nobody can catch up.
    if (!race && left.length == 1 && done.every((s) => (scores[s] ?? 0) < (scores[left.first] ?? 0))) finish(left);
  }

  void _best() {
    final top = seats.map((s) => scores[s] ?? 0).reduce(max), best = seats.where((s) => (scores[s] ?? 0) == top).toList();
    finish(best.length == seats.length ? [] : best);
  }

  @override
  void timeout(int now) {
    switch (step) {
      case 'load':
        // Whoever is still loading joins in late.
        step = 'go';
        timer(now, countMs);
      case 'go':
        step = 'run';
        timer(now, secs * 1000);
      default:
        _best();
    }
  }

  /// A step of about a second and a quarter, as a person of that strength would do.
  @override
  Json? bot(String pid, int level) {
    if (step != 'run' || done.contains(pid)) return null;
    final had = scores[pid] ?? 0;
    int more(List<int> of) => (of[level] * (.6 + rng.nextDouble() * .8)).round();
    final (add, out) = switch (kind) {
      'tower' => (rng.nextInt(2) * more(const [26, 34, 46]), const [.05, .03, .015][level]),
      '2048' => (more(const [26, 44, 68]), 0.0),
      'maze' => (more(const [30, 42, 58]) * 3 ~/ (level + 2), 0.0),
      _ => (more(const [8, 11, 14]), 0.0),
    };
    final n = race ? min(lap, had + add) : had + add;
    return {'score': n, 'over': race ? n == lap : rng.nextDouble() < out};
  }

  @override
  void remove(String pid, int now) {
    seats.remove(pid);
    done.remove(pid);
    scores.remove(pid);
    _loaded(now);
    _judge();
  }
}
