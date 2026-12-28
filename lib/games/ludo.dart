import 'game.dart';

/// Four corners, clockwise. A piece counts its own steps: [yard], then 0..50
/// around the track, 51..55 up its own lane, and [home].
///
/// The host paces every throw and walk with a timer, so all phones show the
/// same moment and nobody can move while a piece is still walking.
class Ludo extends Game {
  Ludo(super.seats, super.rng, {this.pieces = 4}) {
    for (final (i, s) in seats.indexed) {
      // Two players sit across from each other.
      corner[s] = seats.length == 2 ? i * 2 : i;
      at[s] = [for (var k = 0; k < pieces; k++) pieces == 2 && k == 0 ? 0 : yard];
    }
  }

  static const yard = -1, home = 56;
  static const turnMs = 20000, rollMs = 1260, hopMs = 170, cutMs = 620, restMs = 260;

  /// Squares counted from the first corner: four starts and four stars.
  static const starts = [0, 13, 26, 39], stars = [8, 21, 34, 47];

  final int pieces;
  final Map<String, int> corner = {};
  final Map<String, List<int>> at = {};

  /// roll: waiting for a throw. move: waiting for a pick. busy: something moves.
  String step = 'roll';
  int turn = 0, sixes = 0, rolls = 0, moves = 0;
  int? die;

  /// The last throw led nowhere: `six` for a third six, `none` for no move.
  String? stuck;
  Json? last;
  void Function(int now)? _next;

  static int walkMs(int from, int to, {required bool cut}) => (from == yard ? 2 : to - from) * hopMs + (cut ? cutMs : 0) + restMs;

  /// The shared square under a piece, or null in its yard, lane or home.
  static int? square(int corner, int at) => at < 0 || at > 50 ? null : (corner * 13 + at) % 52;
  static bool safe(int square) => starts.contains(square) || stars.contains(square);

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

  /// Pieces of the player whose turn it is that can use the die.
  List<int> get can {
    final mine = at[seats[turn]]!;
    return [
      for (var i = 0; i < pieces; i++)
        if (mine[i] == yard ? die == 6 : mine[i] + die! <= home) i,
    ];
  }

  void _roll(int now) {
    die = rng.nextInt(6) + 1;
    rolls++;
    sixes = die == 6 ? sixes + 1 : 0;
    stuck = sixes == 3
        ? 'six'
        : can.isEmpty
        ? 'none'
        : null;
    _busy(now, rollMs + (stuck == null ? 0 : 900), stuck == null ? _choose : _pass);
  }

  void _choose(int now) {
    // Nothing to think about when every choice is the same.
    if ({for (final i in can) at[seats[turn]]![i]}.length == 1) return _move(can.first, now);
    step = 'move';
    timer(now, turnMs);
  }

  int _to(int from) => from == yard ? 0 : from + die!;

  /// Rival pieces sent back when [p] lands on its own step [to].
  List<(String, int)> _hits(String p, int to) {
    final sq = square(corner[p]!, to);
    if (sq == null || safe(sq)) return const [];
    return [
      for (final s in seats)
        if (s != p)
          for (var i = 0; i < pieces; i++)
            if (square(corner[s]!, at[s]![i]) == sq) (s, i),
    ];
  }

  void _move(int i, int now) {
    final p = seats[turn], from = at[p]![i], to = _to(from), hits = _hits(p, to);
    last = {
      'p': p,
      'i': i,
      'from': from,
      'to': to,
      'cut': [
        for (final (s, k) in hits) [s, k, at[s]![k]],
      ],
    };
    moves++;
    at[p]![i] = to;
    for (final (s, k) in hits) {
      at[s]![k] = yard;
    }
    final won = at[p]!.every((x) => x == home), again = die == 6 || hits.isNotEmpty || to == home;
    _busy(
      now,
      walkMs(from, to, cut: hits.isNotEmpty),
      won
          ? (_) => finish([p])
          : again
          ? _ready
          : _pass,
    );
  }

  @override
  Json view(String pid) => {
    'turn': seats[turn],
    'step': step,
    'corner': corner,
    'at': at,
    'die': die,
    'rolls': rolls,
    'moves': moves,
    'last': last,
    'stuck': stuck,
    'again': step == 'roll' && last != null && last!['p'] == seats[turn] && stuck == null,
    'can': step == 'move' ? can : const <int>[],
  };

  @override
  String? act(String pid, Json a, int now) {
    if (pid != seats[turn]) return 'Not your turn yet';
    // A second tap on the die is no mistake.
    if (step == 'busy') return null;
    if (step == 'roll') {
      if (a['roll'] != true) return 'Roll the dice first';
      _roll(now);
      return null;
    }
    final i = intOf(a['i']);
    if (i == null || !can.contains(i)) return 'That piece cannot move';
    _move(i, now);
    return null;
  }

  @override
  void timeout(int now) => switch (step) {
    'busy' => _next!(now),
    'roll' => _roll(now),
    _ => _move(_best(), now),
  };

  @override
  Json? bot(String pid, int level) {
    if (pid != seats[turn] || step == 'busy') return null;
    if (step == 'roll') return {'roll': true};
    return {
      'i': rng.nextDouble() > const [.25, .75, 1.0][level] ? can[rng.nextInt(can.length)] : _best(),
    };
  }

  int _best() => can.reduce((a, b) => _worth(b) > _worth(a) ? b : a);

  double _worth(int i) {
    final p = seats[turn], from = at[p]![i], to = _to(from);
    var w = to * .1;
    for (final (s, k) in _hits(p, to)) {
      w += 40 + at[s]![k];
    }
    if (to == home) w += 45;
    if (from == yard) w += 30;
    if (to > 50 && from <= 50) w += 18;
    // Leaving danger is worth as much as walking into it costs.
    return w + _danger(p, from) - _danger(p, to);
  }

  /// How much [p] stands to lose on step [x]: rivals up to six squares behind.
  double _danger(String p, int x) {
    final sq = square(corner[p]!, x);
    if (sq == null || safe(sq)) return 0;
    var near = 0;
    for (final s in seats) {
      if (s == p) continue;
      for (final y in at[s]!) {
        final from = square(corner[s]!, y);
        if (from == null) continue;
        final gap = (sq - from) % 52;
        if (gap >= 1 && gap <= 6) near++;
      }
    }
    return near * (6 + x * .5);
  }

  @override
  void remove(String pid, int now) {
    final i = seats.indexOf(pid);
    if (i < 0) return;
    seats.removeAt(i);
    corner.remove(pid);
    at.remove(pid);
    if (last?['p'] == pid) last = null;
    if (i < turn) turn--;
    if (i != turn) return;
    turn %= seats.length;
    sixes = 0;
    _ready(now);
  }
}
