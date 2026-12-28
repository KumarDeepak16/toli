import 'dart:math';

import 'arcade.dart';
import 'bingo.dart';
import 'doodle.dart';
import 'guess.dart';
import 'ludo.dart';
import 'rps.dart';
import 'tictactoe.dart';
import 'ulta.dart';

typedef Json = Map<String, dynamic>;

/// One round of a game. Lives only on the host: guests send actions and
/// receive [view]s, so a guest can never see or change what it should not.
abstract class Game {
  Game(this.seats, this.rng);

  final List<String> seats;
  final Random rng;

  /// Epoch ms at which [timeout] must run, or null when nothing is timed.
  int? deadline;

  /// Full length of the current timer, so clients can draw a progress ring.
  int span = 0;

  /// Null while playing. Empty means a draw.
  List<String>? winners;

  void start(int now);
  Json view(String pid);

  /// Applies a player's move. Returns null when accepted, else a reason to show.
  String? act(String pid, Json a, int now);
  void timeout(int now);

  /// The move a CPU at [level] 0..2 makes right now, or null if it has none.
  Json? bot(String pid, int level);

  void remove(String pid, int now);

  void timer(int now, int ms) {
    span = ms;
    deadline = now + ms;
  }

  void finish(List<String> w) {
    winners = w;
    deadline = null;
  }
}

/// Reads an int from untrusted input.
int? intOf(Object? v) => v is int ? v : null;

class GameInfo {
  const GameInfo(this.kind, this.name, this.tagline, this.max, this.options, {this.live = false});
  final String kind, name, tagline;
  final int max;

  /// For people only, never with a CPU.
  final bool live;

  /// option key -> (label, allowed values, value labels). First value is default.
  final Map<String, (String, List<int>, List<String>)> options;
}

const games = [
  GameInfo('ludo', 'Ludo', 'Race everyone home', 4, {
    'pieces': ('Length', [4, 2], ['Classic, 4 pieces', 'Quick, 2 pieces']),
  }),
  GameInfo('ulta', 'Rewind', 'Sing it, flip it, guess it', 8, {
    'secs': ('Guessing time', [120, 60, 180], ['2 min', '1 min', '3 min']),
    'rec': ('Length of the song', [8, 5, 15], ['8 s', '5 s', '15 s']),
  }, live: true),
  GameInfo('doodle', 'Doodle', 'Everybody draws', 8, {
    'secs': ('Drawing time', [30, 60, 90], ['30 s', '60 s', '90 s']),
  }),
  GameInfo('tower', 'Tower', 'Stack it higher', 8, {
    'secs': ('Time limit', [90, 60, 120], ['90 s', '60 s', '2 min']),
  }),
  GameInfo('2048', '2048', 'Swipe faster than they do', 8, {
    'secs': ('Time', [120, 60, 180], ['2 min', '1 min', '3 min']),
  }),
  GameInfo('hexgl', 'HexGL', 'One lap, full speed', 8, {
    'secs': ('Time limit', [180, 120], ['3 min', '2 min']),
  }),
  GameInfo('maze', 'Maze', 'First to the star wins', 8, {
    'form': ('Pattern', [0, 1, 2, 3], ['Square', 'Round', 'Honeycomb', 'Triangle']),
    'level': ('Level', [0, 1, 2], ['Easy', 'Medium', 'Hard']),
    'secs': ('Time limit', [120, 60, 180], ['2 min', '1 min', '3 min']),
  }),
  GameInfo('bingo', 'Bingo', 'Five lines first', 8, {
    'fast': ('Pace', [0, 1], ['Slow, take turns', 'Fast, auto call']),
  }),
  GameInfo('ttt', 'Tic Tac Toe', 'Three in a row', 2, {}),
  GameInfo('rps', 'Stone Paper Scissors', 'Last hand wins', 8, {}),
  GameInfo('guess', 'Guess the Number', 'Crack each other\'s number', 8, {
    'max': ('Range', [100, 50, 500], ['1 to 100', '1 to 50', '1 to 500']),
  }),
];

GameInfo infoOf(String kind) => games.firstWhere((g) => g.kind == kind);

enum Phase { intro, play, roundEnd, matchEnd }

/// Best-of-N around a [Game]: rounds, scores, CPU moves and timers.
/// Time is always passed in, so tests can run a whole match instantly.
class Match {
  Match({required this.id, required this.kind, required this.bestOf, required this.opts, required List<String> seats, required this.bots, Random? rng})
    : seats = [...seats],
      all = [...seats],
      rng = rng ?? Random.secure(),
      wins = {for (final s in seats) s: 0};

  static const introMs = 2000, nextIntroMs = 1600, roundEndMs = 1700;

  /// Drawings and songs need a longer look than a finished board.
  static const lookMs = {'doodle': 5000, 'ulta': 6000};

  final String id, kind;
  final int bestOf;
  final Json opts;
  final List<String> seats, all;

  /// CPU player id -> level.
  final Map<String, int> bots;
  final Random rng;
  final Map<String, int> wins;

  int round = 0;
  Phase phase = Phase.intro;
  late Game game;
  int? _phaseEnds;
  final Map<String, int> _botAt = {};
  List<String> matchWinners = [];

  /// Who won the round before this one.
  List<String> lastWinners = const [];

  /// People who tapped to go on after a round.
  final Set<String> ready = {};

  static String? validate(String kind, int bestOf, Json opts, int seats) {
    final info = games.where((g) => g.kind == kind).firstOrNull;
    if (info == null) return 'Unknown game';
    if (!const [1, 3, 5, 7].contains(bestOf)) return 'Pick best of 1, 3, 5 or 7';
    if (seats < 2) return 'Needs at least 2 players';
    if (seats > info.max) return '${info.name} takes up to ${info.max} players';
    for (final MapEntry(:key, :value) in info.options.entries) {
      if (!value.$2.contains(opts[key] ?? value.$2.first)) return 'Bad ${value.$1.toLowerCase()}';
    }
    return null;
  }

  int opt(String k) => intOf(opts[k]) ?? infoOf(kind).options[k]!.$2.first;

  void begin(int now) => _newRound(now);

  void _newRound(int now) {
    if (round > 0) lastWinners = game.winners ?? const [];
    round++;
    // The opener moves one seat every round so nobody keeps the first move.
    final order = [for (var i = 0; i < seats.length; i++) seats[(i + round - 1) % seats.length]];
    game = switch (kind) {
      'doodle' => Doodle(order, rng, secs: opt('secs'), humans: order.where((s) => !bots.containsKey(s)).length),
      'bingo' => Bingo(order, rng, fast: opt('fast') == 1),
      'ttt' => TicTacToe(order, rng),
      'ulta' => Ulta(order, rng, secs: opt('secs')),
      'ludo' => Ludo(order, rng, pieces: opt('pieces')),
      'rps' => Rps(order, rng),
      final k when Arcade.kinds.contains(k) => Arcade(
        order,
        rng,
        k,
        secs: opt('secs'),
        humans: {...order.where((s) => !bots.containsKey(s))},
        level: k == 'maze' ? opt('level') : 1,
      ),
      _ => Guess(order, rng, max: opt('max')),
    };
    phase = Phase.intro;
    _phaseEnds = now + (round == 1 ? introMs : nextIntroMs);
    _botAt.clear();
    ready.clear();
  }

  /// The next moment [wake] has something to do.
  int? get wakeAt {
    final t = [
      ?_phaseEnds,
      if (phase == Phase.play) ...[?game.deadline, ..._botAt.values],
    ];
    return t.isEmpty ? null : t.reduce(min);
  }

  void wake(int now) {
    if (_phaseEnds case final e? when now >= e) {
      _phaseEnds = null;
      if (phase == Phase.intro) {
        phase = Phase.play;
        game.start(now);
      } else if (phase == Phase.roundEnd) {
        _newRound(now);
        return;
      }
    }
    if (phase != Phase.play) return;
    for (final b in [..._botAt.keys]) {
      if (now < _botAt[b]! || game.winners != null) continue;
      _botAt.remove(b);
      final move = game.bot(b, bots[b] ?? 1);
      if (move != null) game.act(b, move, now);
    }
    if (game.winners == null && game.deadline != null && now >= game.deadline!) game.timeout(now);
    _settle(now);
  }

  String? act(String pid, Json a, int now) {
    if (!seats.contains(pid)) return 'You are watching this one';
    if (phase == Phase.roundEnd && a['next'] == true) {
      ready.add(pid);
      _hurry(now);
      return null;
    }
    // A tap that comes a moment late is no mistake.
    if (a['next'] == true) return null;
    if (phase != Phase.play) return 'Hold on';
    final err = game.act(pid, a, now);
    if (err == null) _settle(now);
    return err;
  }

  /// No need to wait once every person has tapped.
  void _hurry(int now) {
    if (phase == Phase.roundEnd && ready.isNotEmpty && seats.every((s) => bots.containsKey(s) || ready.contains(s))) _newRound(now);
  }

  void _settle(int now) {
    if (phase != Phase.play) return;
    final w = game.winners;
    if (w == null) {
      for (final b in bots.keys) {
        if (!_botAt.containsKey(b) && seats.contains(b) && game.bot(b, bots[b]!) != null) {
          // In Bingo a number is read out first, so CPUs take a breath. Ludo has many small turns, so they hurry.
          final (wait, more) = switch (kind) {
            'ludo' => (350, 500),
            'bingo' when game.view(b)['turn'] != null => (1700, 1100),
            _ => (700, 1100),
          };
          _botAt[b] = now + wait + rng.nextInt(more);
        }
      }
      return;
    }
    _botAt.clear();
    for (final p in w) {
      wins[p] = (wins[p] ?? 0) + 1;
    }
    final top = seats.map((s) => wins[s]!).reduce(max);
    final leaders = [
      for (final s in seats)
        if (wins[s] == top) s,
    ];
    // Majority ends it early. A tie after the last round gets two deciders at most.
    final done = leaders.length == 1 ? (top > bestOf ~/ 2 || round >= bestOf) : round >= bestOf + (bestOf == 1 ? 0 : 2);
    if (done) {
      _end(leaders.length == seats.length ? [] : leaders);
    } else {
      phase = Phase.roundEnd;
      _phaseEnds = now + (lookMs[kind] ?? roundEndMs);
    }
  }

  void _end(List<String> w) {
    phase = Phase.matchEnd;
    _phaseEnds = null;
    matchWinners = w;
  }

  /// A player is gone for good. The rest play on when enough are left.
  void remove(String pid, int now) {
    if (!seats.contains(pid) || phase == Phase.matchEnd) return;
    seats.remove(pid);
    _botAt.remove(pid);
    if (seats.length < 2) {
      if (phase == Phase.play) game.deadline = null;
      _end([...seats]);
      return;
    }
    if (phase == Phase.intro || phase == Phase.play) game.remove(pid, now);
    _hurry(now);
    _settle(now);
  }

  Json view(String pid, int now) {
    final end = phase == Phase.play ? game.deadline : null;
    return {
      'id': id,
      'kind': kind,
      'bestOf': bestOf,
      if (phase == Phase.roundEnd) 'ready': [...ready],
      'opts': opts,
      'seats': seats,
      'all': all,
      'round': round,
      'wins': wins,
      'phase': phase.index,
      'left': end == null ? null : max(0, end - now),
      'span': game.span,
      'winners': game.winners,
      'last': lastWinners,
      'champs': matchWinners,
      'g': phase == Phase.intro ? null : game.view(pid),
    };
  }
}
