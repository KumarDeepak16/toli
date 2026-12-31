import 'dart:math';

import 'game.dart';

/// Games everybody plays at the same moment, each on the own phone. For now that is Tower.
/// The phones report their score, the host waits until all have loaded, starts them together,
/// and ends the round when the last one is out. The best score wins.
class Arcade extends Game {
  Arcade(super.seats, super.rng, this.kind, {this.secs = 0, this.endless = false, this.humans = const {}}) : seed = rng.nextInt(1 << 31);

  static const kinds = ['tower'];
  static const loadMs = 15000, countMs = 3000;

  /// Without a time limit, a round in which nobody does anything for this long is over.
  static const idleMs = 30000;

  /// More than anyone can reach. Keeps nonsense from a broken phone out.
  static const most = 4000000;

  final String kind;

  /// 0 plays until everyone is out.
  final int secs;

  /// No misses end it, so whoever has enough says so, and a break may be long.
  final bool endless;
  int get _idle => endless ? 10 * idleMs : idleMs;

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
    if (n == null || n < 0 || n > most) return 'That score makes no sense';
    // A last number that arrives after the end is no mistake.
    if (step != 'run' || done.contains(pid)) return null;
    // Someone who came back starts again from nothing, but keeps what they had.
    scores[pid] = max(scores[pid] ?? 0, n);
    if (a['over'] == true) done.add(pid);
    if (secs == 0) timer(now, _idle);
    _judge();
    return null;
  }

  void _judge() {
    // The last one standing plays on, even when ahead: how high does it go?
    if (winners == null && step == 'run' && seats.every(done.contains)) _best();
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
        timer(now, secs == 0 ? _idle : secs * 1000);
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
    return {
      'score': had + rng.nextInt(2) * more(const [26, 34, 46]),
      'over': rng.nextDouble() < const [.05, .03, .015][level],
    };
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
