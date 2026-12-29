import 'dart:math';

import 'game.dart';

typedef Glasses = List<List<int>>;

/// Sharbat: sort the colours until every glass holds one. Everybody gets the same three
/// tables and plays at the own pace. Most tables wins, then the least time. Alone there is no end:
/// the next table has one colour more, and from ten on they come as they like.
///
/// The host plays every pour along, so nobody can be done before they are.
class Sort extends Game {
  Sort(super.seats, super.rng, {int level = 0, this.up}) {
    tables = [
      for (final n in up == null ? colours[level] : [_many()]) deal(n, rng),
    ];
    for (final s in seats) {
      _all[s] = _Place(tables.first);
    }
  }

  /// How many a glass holds, and how many start empty.
  static const full = 4, spare = 2;

  /// How many different drinks there are.
  static const kinds = 11;

  /// Colours on each of the three tables, for easy, medium and hard.
  static const colours = [
    [4, 5, 7],
    [5, 7, 9],
    [7, 9, 11],
  ];

  /// Alone: how many tables this player has behind them. Null with others.
  int? up;
  int _many() => up! < 8 ? 3 + up! : 6 + rng.nextInt(6);

  /// Nobody waits longer than this for the last one.
  static const capMs = 10 * 60 * 1000;

  late final List<Glasses> tables;
  final Map<String, _Place> _all = {};
  int _from = 0;

  static Glasses copy(Glasses g) => [
    for (final x in g) [...x],
  ];

  /// How many layers move from glass [a] to [b]. 0 when they do not fit.
  static int pours(Glasses g, int a, int b) {
    if (a == b || a < 0 || b < 0 || a >= g.length || b >= g.length || g[a].isEmpty || g[b].length == full) return 0;
    final c = g[a].last;
    if (g[b].isNotEmpty && g[b].last != c) return 0;
    var n = 0;
    while (n < g[a].length && g[a][g[a].length - 1 - n] == c) {
      n++;
    }
    return min(n, full - g[b].length);
  }

  static void pour(Glasses g, int a, int b, int n) {
    g[b].addAll(g[a].sublist(g[a].length - n));
    g[a].length -= n;
  }

  static bool pure(List<int> glass) => glass.length == full && glass.every((c) => c == glass.first);
  static bool sorted(Glasses g) => g.every((x) => x.isEmpty || pure(x));

  /// A table that can be solved, checked by solving it.
  static Glasses deal(int n, Random rng) {
    // Not always the same drinks.
    final drinks = [for (var i = 0; i < kinds; i++) i]..shuffle(rng);
    while (true) {
      final all = [
        for (var c = 0; c < n; c++)
          for (var i = 0; i < full; i++) drinks[c],
      ]..shuffle(rng);
      final g = [for (var i = 0; i < n; i++) all.sublist(i * full, (i + 1) * full), for (var i = 0; i < spare; i++) <int>[]];
      if (!g.any((x) => x.isNotEmpty && pure(x)) && solve(g) != null) return g;
    }
  }

  /// The pours that sort [start], not always the fewest. Null when none were found in good time.
  static List<(int, int)>? solve(Glasses start) {
    final seen = <String>{}, path = <(int, int)>[];
    var left = 6000;
    bool go(Glasses g) {
      if (sorted(g)) return true;
      // The order of the glasses makes no difference.
      if (left-- <= 0 || !seen.add(([for (final x in g) x.join(',')]..sort()).join('|'))) return false;
      final next = <(int, int, int)>[];
      for (var a = 0; a < g.length; a++) {
        if (g[a].isEmpty || pure(g[a])) continue;
        final one = g[a].every((c) => c == g[a].first);
        var empty = false;
        for (var b = 0; b < g.length; b++) {
          final n = pours(g, a, b);
          if (n == 0) continue;
          if (g[b].isEmpty) {
            // Into one empty glass or the other is the same, and moving a whole glass is nothing.
            if (one || empty) continue;
            empty = true;
          }
          next.add((a, b, (g[b].isEmpty ? 0 : 10 + g[b].length) + n));
        }
      }
      next.sort((x, y) => y.$3.compareTo(x.$3));
      for (final (a, b, _) in next) {
        final h = copy(g);
        pour(h, a, b, pours(h, a, b));
        path.add((a, b));
        if (go(h)) return true;
        path.removeLast();
      }
      return false;
    }

    return go(copy(start)) ? path : null;
  }

  @override
  void start(int now) {
    _from = now;
    if (up == null) timer(now, capMs);
  }

  @override
  Json view(String pid) => {
    'tables': tables.length,
    'up': ?up,
    'places': {
      for (final s in seats) s: {'done': _all[s]!.times.length, 'ms': _all[s]!.times.lastOrNull ?? 0, 'out': _all[s]!.out, 'part': _part(_all[s]!)},
    },
    if (_all[pid] case final p?) ...{'glasses': p.now, 'n': p.n},
  };

  /// How far along this table is, in percent: glasses that are ready.
  static int _part(_Place p) => p.now.where(pure).length * 100 ~/ (p.now.length - spare);

  @override
  String? act(String pid, Json a, int now) {
    final p = _all[pid]!;
    news = false;
    // A tap that comes after the end is no mistake.
    if (p.out || p.times.length == tables.length) return null;
    if (a['give'] == true) {
      p.out = true;
      news = true;
      _judge();
      return null;
    }
    if (a['wait'] == true) return null;
    if (a['new'] == true && up != null) {
      // Another one with as many colours.
      tables.last = deal(tables.last.length - spare, rng);
      p
        ..now = copy(tables.last)
        ..back.clear()
        ..n += 1;
      news = true;
      return null;
    }
    if (a['undo'] == true) {
      if (p.back.isEmpty) return null;
      p
        ..now = p.back.removeLast()
        ..n += 1;
      news = true;
      return null;
    }
    if (a['again'] == true) {
      p
        ..now = copy(tables[p.times.length])
        ..back.clear()
        ..n += 1;
      news = true;
      return null;
    }
    final x = intOf(a['a']), y = intOf(a['b']);
    final n = x == null || y == null ? 0 : pours(p.now, x, y);
    if (n == 0) {
      // The phone shows something else than the host has. It counts, and what is true goes back.
      p.n++;
      news = true;
      return null;
    }
    final before = p.now.where(pure).length;
    p.back.add(copy(p.now));
    pour(p.now, x!, y!, n);
    p.n++;
    news = p.now.where(pure).length != before;
    if (!sorted(p.now)) return null;
    p.times.add(now - _from);
    if (up != null) {
      up = up! + 1;
      tables.add(deal(_many(), rng));
    }
    if (p.times.length < tables.length) {
      p
        ..now = copy(tables[p.times.length])
        ..back.clear()
        ..plan = null;
    }
    _judge();
    return null;
  }

  /// Better first: more tables, then less time.
  int _rank(String a, String b) {
    final x = _all[a]!.times, y = _all[b]!.times;
    return x.length != y.length ? y.length - x.length : (x.lastOrNull ?? 0) - (y.lastOrNull ?? 0);
  }

  void _judge({bool over = false}) {
    if (winners != null || !over && seats.any((s) => !_all[s]!.out && _all[s]!.times.length < tables.length)) return;
    final best = [...seats]..sort(_rank);
    final w = seats.length == 1 || _all[best.first]!.times.isEmpty ? <String>[] : seats.where((s) => _rank(s, best.first) == 0).toList();
    finish(w.length == seats.length ? [] : w);
  }

  @override
  void timeout(int now) => _judge(over: true);

  @override
  Json? bot(String pid, int level) {
    final p = _all[pid]!;
    if (p.out || p.times.length == tables.length) return null;
    // Weaker ones stop to think more often.
    if (rng.nextDouble() < const [.55, .3, .08][level]) return const {'wait': true};
    final plan = p.plan ??= (solve(p.now) ?? const []);
    // A CPU never undoes, so what it has poured on this table is where it is in the plan.
    final i = p.back.length;
    return i < plan.length ? {'a': plan[i].$1, 'b': plan[i].$2} : const {'give': true};
  }

  @override
  void remove(String pid, int now) {
    seats.remove(pid);
    _all.remove(pid);
    _judge();
  }
}

/// Where one player is.
class _Place {
  _Place(Glasses first) : now = Sort.copy(first);
  Glasses now;
  final List<Glasses> back = [];

  /// When each table was done, since the start.
  final List<int> times = [];
  bool out = false;

  /// Moves taken so far, so a phone knows whether it is up to date.
  int n = 0;
  List<(int, int)>? plan;
}
