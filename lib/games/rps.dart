import 'game.dart';

/// 0 stone, 1 paper, 2 scissors. With more than two players the losing hand
/// is knocked out each throw until one is left.
class Rps extends Game {
  Rps(super.seats, super.rng) : alive = [...seats];

  static const throwMs = 8000, showMs = 2600;
  final List<String> alive;
  final Map<String, int> hands = {};
  bool show = false;
  int turn = 0;

  @override
  void start(int now) => timer(now, throwMs);

  @override
  Json view(String pid) => {
    'show': show,
    'throw': turn,
    'alive': alive,
    'locked': [...hands.keys],
    'hands': show ? hands : {pid: ?hands[pid]},
  };

  @override
  String? act(String pid, Json a, int now) {
    if (show) return 'Hold on';
    if (!alive.contains(pid)) return 'You are out this round';
    if (hands.containsKey(pid)) return 'Your hand is locked';
    final h = intOf(a['h']);
    if (h == null || h < 0 || h > 2) return 'Stone, paper or scissors';
    hands[pid] = h;
    if (hands.length == alive.length) _reveal(now);
    return null;
  }

  void _reveal(int now) {
    show = true;
    timer(now, showMs);
  }

  @override
  void timeout(int now) {
    if (!show) {
      for (final p in alive) {
        hands[p] ??= rng.nextInt(3);
      }
      return _reveal(now);
    }
    final kinds = {for (final p in alive) ?hands[p]};
    if (kinds.length == 2) {
      final [a, b] = [...kinds];
      final best = (a - b) % 3 == 1 ? a : b;
      alive.removeWhere((p) => hands[p] != best);
    }
    if (alive.length == 1) return finish([...alive]);
    show = false;
    turn++;
    hands.clear();
    timer(now, throwMs);
  }

  @override
  Json? bot(String pid, int level) =>
      show || !alive.contains(pid) || hands.containsKey(pid) ? null : {'h': rng.nextInt(3)};

  @override
  void remove(String pid, int now) {
    seats.remove(pid);
    alive.remove(pid);
    hands.remove(pid);
    if (deadline == null) return;
    if (alive.length == 1) return finish([...alive]);
    if (!show && alive.isNotEmpty && hands.length == alive.length) _reveal(now);
  }
}
