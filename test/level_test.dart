import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/level.dart';

void main() {
  test('levels start at 1, only go up, and progress stays inside a level', () {
    expect([Level.of(0), Level.of(59), Level.of(60), Level.of(600), Level.of(2700)], [1, 1, 2, 5, 10]);
    var last = 1;
    for (var s = 0; s < 20000; s += 7) {
      final l = Level.of(s);
      expect(l, greaterThanOrEqualTo(last));
      expect(Level.floorOf(l), lessThanOrEqualTo(s));
      expect(Level.progress(s), inInclusiveRange(0, .9999));
      last = l;
    }
    expect(Level.title(1), 'Rookie');
    expect(Level.title(999), 'Legend');
  });

  test('better results earn more', () {
    int p({bool won = false, bool tied = false, int rounds = 0, int people = 2, int cpu = 1, int streak = 0}) =>
        Level.points(won: won, tied: tied, roundsWon: rounds, people: people, toughest: cpu, streak: streak);
    expect(p(), greaterThan(0));
    expect(p(tied: true), greaterThan(p()));
    expect(p(won: true, rounds: 2), greaterThan(p(tied: true, rounds: 1)));
    expect(p(won: true, cpu: 2), greaterThan(p(won: true, cpu: 0)));
    expect(p(won: true, people: 8), greaterThan(p(won: true)));
    expect(p(won: true, streak: 3), greaterThan(p(won: true)));
  });
}
