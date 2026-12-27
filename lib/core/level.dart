import 'dart:math';

/// Score grows by itself with every finished match, and the level follows.
abstract final class Level {
  static const titles = ['Rookie', 'Regular', 'Sharp', 'Pro', 'Master', 'Legend'];

  /// Points for one match. Winning, longer matches, bigger tables and
  /// stronger CPUs are worth more; showing up always counts for something.
  static int points({required bool won, required bool tied, required int roundsWon, required int people, required int toughest, required int streak}) {
    final table = 1 + (people - 2).clamp(0, 6) * .15, rival = const [.6, 1.0, 1.4][toughest.clamp(0, 2)];
    final base = 10 + roundsWon * 6 + (won ? 30 + min(streak, 5) * 4 : (tied ? 12 : 0));
    return (base * table * rival).round();
  }

  /// Level 2 at 60 points, 5 at 600, 10 at 2700: each step asks a bit more.
  static int of(int score) => (1 + (sqrt(1 + 8 * score / 60) - 1) / 2).floor();
  static int floorOf(int level) => 60 * level * (level - 1) ~/ 2;
  static double progress(int score) {
    final l = of(score), a = floorOf(l), b = floorOf(l + 1);
    return (score - a) / (b - a);
  }

  static String title(int level) => titles[((level - 1) ~/ 3).clamp(0, titles.length - 1)];
}
