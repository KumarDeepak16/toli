import 'dart:math';

import 'game.dart';
import 'sketches.dart';

/// Everyone draws the same word, then the room votes.
/// A stroke is [colour, size, x0, y0, x1, y1, ...] on a 1000 x 1000 canvas. A size above [even]
/// is a line of one width, and [area] fills what the points go around.
class Doodle extends Game {
  Doodle(super.seats, super.rng, {required this.secs, required this.humans}) {
    // With a CPU at the table only what it can draw.
    ideas = [
      for (final w in humans < seats.length ? {...sketches.keys, ...words} : words)
        if (humans == seats.length || sketchFor(w) != null) w,
    ]..shuffle(rng);
    for (final s in seats) {
      art[s] = [];
    }
  }

  static const pickMs = 45000, readyMs = 3000, collectMs = 900, voteMs = 45000;
  static const even = 200, area = 400;

  /// The last colour is the eraser.
  static const colours = 25, eraser = 24, maxStrokes = 400, maxPoints = 30000;

  final int secs, humans;

  /// All of them, in another order every round. The one who picks wanders through them.
  late final List<String> ideas;
  final Map<String, List<List<int>>> art = {};
  final Map<String, String> votes = {};
  final Set<String> done = {};

  /// Seats the CPU voted from.
  final Set<String> _cpus = {};

  /// pick -> draw -> collect (late strokes still in flight) -> vote
  String step = 'pick';
  String? word;
  List<String> options = [];

  /// Every drawing in the order it was first shown, so cards never move.
  List<String> shown = [];

  String get picker => seats.first;

  @override
  void start(int now) => timer(now, pickMs);

  @override
  Json view(String pid) => {
    'step': step,
    'picker': picker,
    if (pid == picker && step == 'pick') 'ideas': ideas,
    'word': word,
    'secs': secs,
    'done': [...done],
    'options': options,
    'shown': shown,
    'voted': [...votes.keys],
    'mine': votes[pid],
    // Votes stay secret until the round is settled.
    if (winners != null) 'votes': votes,
  };

  /// Drawings are large, so they travel once, outside [view].
  Map<String, List<List<int>>> get gallery => step == 'vote' || winners != null ? art : const {};

  @override
  String? act(String pid, Json a, int now) {
    switch (step) {
      case 'pick':
        if (pid != picker) return 'Waiting for the word';
        final w = a['word'];
        if (w is! String) return 'Type a word';
        final clean = w.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (clean.isEmpty) return 'Type a word';
        if (clean.length > 30) return 'Keep it under 30 letters';
        _draw(clean, now);
      case 'draw' || 'collect':
        final mine = art[pid]!;
        if (a['s'] case final s?) {
          final stroke = parseStroke(s);
          if (stroke == null) return 'That stroke did not work';
          final used = mine.fold(0, (n, s) => n + s.length);
          if (mine.length >= maxStrokes || used + stroke.length > maxPoints) return 'Canvas is full';
          mine.add(stroke);
        } else if (a['undo'] == true) {
          if (mine.isNotEmpty) mine.removeLast();
        } else if (a['clear'] == true) {
          mine.clear();
        } else if (a['done'] == true && step == 'draw') {
          done.add(pid);
          if (done.length == seats.length) timer(now, min(deadline! - now, collectMs));
        } else {
          return 'Unknown move';
        }
      default:
        final v = a['vote'];
        if (v is! String || !options.contains(v)) return 'Pick one of the drawings';
        // With two people, voting for yourself has to be possible or it never settles.
        if (v == pid && seats.length > 2) return 'Not your own drawing';
        votes[pid] = v;
        if (votes.length == seats.length) _count(now);
    }
    return null;
  }

  static List<int>? parseStroke(Object? s) {
    if (s is! List || s.length < 4 || s.length > 4002 || s.length.isOdd) return null;
    final out = <int>[];
    for (final v in s) {
      if (v is! int) return null;
      out.add(v);
    }
    final size = out[1] > even && out[1] < area ? out[1] - even : out[1];
    if (out[0] < 0 || out[0] >= colours || size != area && (size < 2 || size > 120)) return null;
    for (var i = 2; i < out.length; i++) {
      // As wide as any phone, and as tall as the tallest.
      out[i] = out[i].clamp(0, i.isEven ? 1000 : 2400);
    }
    return out;
  }

  void _draw(String w, int now) {
    word = w;
    step = 'draw';
    timer(now, readyMs + secs * 1000);
  }

  void _vote(int now) {
    step = 'vote';
    options = [
      for (final s in seats)
        if (art[s]!.isNotEmpty) s,
    ]..shuffle(rng);
    shown = [...options];
    if (options.length < 2) return finish(options);
    timer(now, voteMs);
  }

  void _count(int now) {
    final tally = <String, int>{};
    for (final v in votes.values) {
      tally[v] = (tally[v] ?? 0) + 1;
    }
    if (tally.isEmpty) return finish([]);
    final top = tally.values.reduce(max);
    var best = [
      for (final o in options)
        if (tally[o] == top) o,
    ];
    // People outrank CPUs: on a tie the drawings people chose go through. So
    // against one CPU, your single vote settles it.
    if (best.length > 1 && _cpus.isNotEmpty) {
      int people(String o) => votes.entries.where((v) => v.value == o && !_cpus.contains(v.key)).length;
      final most = best.map(people).reduce(max);
      best = best.where((o) => people(o) == most).toList();
    }
    // Tied drawings share the round. Nobody has to vote twice.
    finish(best);
  }

  @override
  void timeout(int now) {
    switch (step) {
      case 'pick':
        _draw(ideas.first, now);
      case 'draw':
        step = 'collect';
        timer(now, collectMs);
      case 'collect':
        _vote(now);
      default:
        _count(now);
    }
  }

  @override
  Json? bot(String pid, int level) {
    switch (step) {
      case 'pick':
        return pid == picker ? {'word': ideas[rng.nextInt(ideas.length)]} : null;
      case 'draw':
        if (done.contains(pid)) return null;
        final plan = _plans[pid] ??= sketchOf(word!, rng, level);
        final n = art[pid]!.length;
        return n < plan.length ? {'s': plan[n]} : {'done': true};
      case 'vote':
        if (votes.containsKey(pid)) return null;
        _cpus.add(pid);
        // CPUs like effort: more ink, more chance. Never their own when others qualify.
        final others = [
          for (final o in options)
            if (o != pid) o,
        ];
        if (others.isEmpty) return {'vote': options.first};
        double ink(String p) => sqrt(art[p]!.fold(0, (n, s) => n + s.length)) + 1;
        var r = rng.nextDouble() * others.fold(0.0, (n, o) => n + ink(o));
        return {'vote': others.firstWhere((o) => (r -= ink(o)) <= 0, orElse: () => others.last)};
    }
    return null;
  }

  final Map<String, List<List<int>>> _plans = {};

  @override
  void remove(String pid, int now) {
    final wasPicker = pid == picker;
    seats.remove(pid);
    done.remove(pid);
    votes.remove(pid);
    if (deadline == null) return;
    if (step == 'pick' && wasPicker) timer(now, pickMs);
    if (step == 'draw' && done.length == seats.length) timer(now, collectMs);
    if (step == 'vote') {
      options.remove(pid);
      shown.remove(pid);
      votes.removeWhere((_, v) => v == pid);
      if (options.length < 2) return finish([...options]);
      if (votes.length == seats.length) _count(now);
    }
  }
}
