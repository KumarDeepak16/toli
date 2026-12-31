import 'game.dart';

class Bingo extends Game {
  Bingo(super.seats, super.rng, {required this.fast}) {
    for (final s in seats) {
      boards[s] = List.generate(25, (i) => i + 1)..shuffle(rng);
      marks[s] = {};
    }
  }

  static const setupMs = 15000, turnMs = 20000, callMs = 3500;
  static final lines = [
    for (var r = 0; r < 5; r++) [for (var c = 0; c < 5; c++) r * 5 + c],
    for (var c = 0; c < 5; c++) [for (var r = 0; r < 5; r++) r * 5 + c],
    [0, 6, 12, 18, 24],
    [4, 8, 12, 16, 20],
  ];

  final bool fast;
  final Map<String, List<int>> boards = {};

  /// Numbers each player has struck. In slow mode every call strikes for all.
  final Map<String, Set<int>> marks = {};
  final List<int> called = [];
  final Set<String> ready = {};
  bool setup = true;
  int turn = 0;

  @override
  void start(int now) => timer(now, setupMs);

  int linesOf(String p) => lines.where((l) => l.every((i) => marks[p]!.contains(boards[p]![i]))).length;

  @override
  Json view(String pid) => {
    'setup': setup,
    'fast': fast,
    'board': boards[pid],
    'marks': [...?marks[pid]],
    'called': called,
    'ready': [...ready],
    'turn': setup || fast ? null : seats[turn],
    // Only your own count. How close the others are stays a surprise.
    'lines': marks.containsKey(pid) ? linesOf(pid) : 0,
    // It is over: everybody may see every card.
    if (winners != null)
      'cards': {
        for (final s in seats)
          s: {
            'board': boards[s],
            'marks': [...marks[s]!],
          },
      },
  };

  @override
  String? act(String pid, Json a, int now) {
    if (setup) {
      if (ready.contains(pid)) return 'Card is locked';
      if (a['shuffle'] == true) {
        boards[pid]!.shuffle(rng);
        return null;
      }
      if (a['ready'] == true) {
        ready.add(pid);
        if (ready.length == seats.length) _play(now);
        return null;
      }
      final i = intOf(a['a']), j = intOf(a['b']);
      if (i == null || j == null || i < 0 || j < 0 || i > 24 || j > 24) return 'Pick two numbers to swap';
      final b = boards[pid]!;
      final t = b[i];
      b[i] = b[j];
      b[j] = t;
      return null;
    }
    final n = intOf(a['n']);
    if (n == null || n < 1 || n > 25) return 'Pick a number from your card';
    if (fast) {
      if (!called.contains(n)) return '$n has not been called';
      if (!marks[pid]!.add(n)) return 'Already marked';
      if (linesOf(pid) >= 5) finish([pid]);
      return null;
    }
    if (pid != seats[turn]) return 'Not your turn yet';
    if (called.contains(n)) return '$n was already called';
    _call(n, now);
    return null;
  }

  void _play(int now) {
    setup = false;
    fast ? timer(now, callMs) : timer(now, turnMs);
  }

  void _call(int n, int now) {
    called.add(n);
    for (final s in seats) {
      marks[s]!.add(n);
    }
    final done = [
      for (final s in seats)
        if (linesOf(s) >= 5) s,
    ];
    if (done.isNotEmpty) return finish(done);
    turn = (turn + 1) % seats.length;
    timer(now, turnMs);
  }

  List<int> get _left => [
    for (var n = 1; n <= 25; n++)
      if (!called.contains(n)) n,
  ];

  @override
  void timeout(int now) {
    if (setup) return _play(now);
    final left = _left;
    if (!fast) return _call(left[rng.nextInt(left.length)], now);
    if (left.isEmpty) {
      final best = seats.map(linesOf).reduce((a, b) => a > b ? a : b);
      return finish([
        for (final s in seats)
          if (linesOf(s) == best) s,
      ]);
    }
    called.add(left[rng.nextInt(left.length)]);
    // After the last number, players get longer to catch up.
    timer(now, left.length == 1 ? 10000 : callMs);
  }

  @override
  Json? bot(String pid, int level) {
    if (setup) return ready.contains(pid) ? null : {'ready': true};
    if (fast) {
      final open = [
        for (final n in called)
          if (!marks[pid]!.contains(n)) n,
      ];
      return open.isEmpty ? null : {'n': open.first};
    }
    if (pid != seats[turn]) return null;
    final left = _left;
    if (rng.nextDouble() > const [.2, .7, 1.0][level]) return {'n': left[rng.nextInt(left.length)]};
    // Prefer the number that sits on the fullest open lines.
    final b = boards[pid]!, m = marks[pid]!;
    double worth(int n) {
      var w = 0.0;
      for (final l in lines) {
        if (!l.any((i) => b[i] == n)) continue;
        final have = l.where((i) => m.contains(b[i])).length;
        w += have * have * have + 1;
      }
      return w;
    }

    left.sort((x, y) => worth(y).compareTo(worth(x)));
    return {'n': left.first};
  }

  @override
  void remove(String pid, int now) {
    final i = seats.indexOf(pid);
    if (i < 0) return;
    seats.removeAt(i);
    ready.remove(pid);
    if (i < turn) turn--;
    turn %= seats.length;
    if (setup) {
      if (deadline != null && ready.length == seats.length) _play(now);
    } else if (!fast) {
      timer(now, turnMs);
    }
  }
}
