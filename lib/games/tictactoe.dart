import 'dart:math';

import 'game.dart';

class TicTacToe extends Game {
  TicTacToe(super.seats, super.rng);

  static const turnMs = 20000;
  static const lines = [
    [0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6], //
  ];

  /// Seat index per cell, -1 when empty.
  final List<int> board = List.filled(9, -1);
  int turn = 0;
  int last = -1;

  @override
  void start(int now) => timer(now, turnMs);

  static List<int>? lineOf(List<int> b) {
    for (final l in lines) {
      if (b[l[0]] >= 0 && b[l[0]] == b[l[1]] && b[l[1]] == b[l[2]]) return l;
    }
    return null;
  }

  @override
  Json view(String pid) => {'board': board, 'turn': seats[turn], 'x': seats[0], 'line': lineOf(board), 'last': last};

  @override
  String? act(String pid, Json a, int now) {
    if (pid != seats[turn]) return 'Not your turn yet';
    final i = intOf(a['i']);
    if (i == null || i < 0 || i > 8) return 'Pick a square';
    if (board[i] >= 0) return 'That square is taken';
    board[i] = turn;
    last = i;
    if (lineOf(board) != null) {
      finish([pid]);
    } else if (!board.contains(-1)) {
      finish([]);
    } else {
      turn = 1 - turn;
      timer(now, turnMs);
    }
    return null;
  }

  List<int> get _free => [
    for (var i = 0; i < 9; i++)
      if (board[i] < 0) i,
  ];

  @override
  void timeout(int now) => act(seats[turn], {'i': _free[rng.nextInt(_free.length)]}, now);

  @override
  Json? bot(String pid, int level) {
    if (pid != seats[turn]) return null;
    final free = _free;
    if (rng.nextDouble() > const [.4, .8, 1.0][level]) return {'i': free[rng.nextInt(free.length)]};
    final scores = {for (final i in free) i: _score(i, turn, turn, 0)};
    final best = scores.values.reduce(max);
    final top = [
      for (final e in scores.entries)
        if (e.value == best) e.key,
    ];
    return {'i': top[rng.nextInt(top.length)]};
  }

  int _score(int i, int who, int me, int depth) {
    board[i] = who;
    int r;
    if (lineOf(board) != null) {
      r = who == me ? 10 - depth : depth - 10;
    } else {
      final next = [for (final j in _free) _score(j, 1 - who, me, depth + 1)];
      r = next.isEmpty ? 0 : next.reduce(who == me ? min : max);
    }
    board[i] = -1;
    return r;
  }

  // Two seats only: the match ends when one leaves.
  @override
  void remove(String pid, int now) {}
}
