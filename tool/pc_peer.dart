// Plays Toli from a computer against a phone or emulator on the same network.
//   flutter test tool/pc_peer.dart --dart-define=CODE=K7M29QXA --dart-define=AT=127.0.0.1   join a room
//   flutter test tool/pc_peer.dart                                                         open a room
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/post.dart';
import 'package:toli/games/arcade.dart';
import 'package:toli/games/game.dart';
import 'package:toli/games/sort.dart';
import 'package:toli/net/broker.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/lan.dart';
import 'package:toli/net/room.dart';

import '../test/stage.dart' show openStore;

void log(Object o) => stdout.writeln('[peer] $o');

void main() {
  test('peer', () async {
    const code = String.fromEnvironment('CODE'), at = String.fromEnvironment('AT', defaultValue: '127.0.0.1');
    final secs = const int.fromEnvironment('SECS', defaultValue: 50);
    final files = FileHub(Directory.systemTemp.createTempSync('toli_peer_'));
    final me = Player(randomId(), 'Asha', [2, 1, 0, 1, 3]);
    final Room room;
    if (code.isEmpty) {
      final h = HostRoom(me, files, door: (k, on) => BrokerDoor(k, on).open());
      log('open: ${await h.open()} code ${h.code}');
      room = h;
    } else {
      final g = GuestRoom(
        me,
        files,
        code,
        // With WAY=broker it comes in as from another network without a direct line.
        dials: [
          const String.fromEnvironment('WAY') == 'broker' ? brokerDial : (k) => lanDial(k, extra: [at]),
        ],
        patience: const Duration(seconds: 40),
      );
      log('joined: ${await g.join()} ${g.ended}');
      room = g;
    }
    room.players.addListener(() => log('players ${[for (final p in room.players.value) '${p.name}${p.online ? '' : ' (away)'}']}'));
    room.net.addListener(() => log('net ${room.net.value.name}'));
    room.notices.listen((n) => log('${n.kind}: ${n.text}'));
    var seen = 0;
    room.chat.addListener(() {
      if (room.chat.items.length > seen) {
        seen = room.chat.items.length;
        final m = room.chat.items.last;
        log('chat ${room.player(m.from)?.name}: ${m.kind} ${'${m.body}'.substring(0, min(60, '${m.body}'.length))}');
      }
    });
    await openStore();
    SoundPost(room, keep: Directory.systemTemp.createTempSync('toli_tapes_'));
    // Answers every turn with the CPU's idea of a sensible move.
    var last = '';
    void turn() {
      final m = room.match.value, g = m?.g;
      if (m == null || g == null || m.phase != Phase.play) return;
      if (Arcade.kinds.contains(m.kind)) {
        final step = '${m.id}${m.round}${g['step']}';
        if (step == last) return;
        last = step;
        if (g['step'] == 'load') room.act({'ready': true});
        if (g['step'] == 'run') {
          var n = 0;
          Timer.periodic(const Duration(seconds: 1), (t) {
            final now = room.match.value;
            if (now == null || now.phase != Phase.play || '${now.id}${now.round}${now.g?['step']}' != step) return t.cancel();
            room.act({'score': n += 25, 'over': n >= 300});
          });
        }
        return;
      }
      if (m.kind == 'sort') {
        final step = '${m.id}${(g['places'] as Map)[me.id]['done']}';
        if (step == last) return;
        last = step;
        final plan = Sort.solve([for (final x in g['glasses'] as List) (x as List).cast<int>().toList()]) ?? const [];
        for (final (i, (a, b)) in plan.indexed) {
          Future<void>.delayed(Duration(milliseconds: 1200 * (i + 1)), () => room.act({'a': a, 'b': b}));
        }
        return;
      }
      final key =
          '${m.id}${m.round}${m.kind == 'rps'
              ? g['throw']
              : m.kind == 'doodle'
              ? g['step']
              : g['turn'] == me.id
              ? DateTime.now().microsecondsSinceEpoch
              : ''}';
      if (key == last) return;
      last = key;
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        final r = Random();
        switch (m.kind) {
          case 'ttt' when g['turn'] == me.id:
            final free = [
              for (final (i, v) in (g['board'] as List).indexed)
                if (v == -1) i,
            ];
            room.act({'i': free[r.nextInt(free.length)]});
          case 'ludo' || 'snakes' when g['turn'] == me.id && g['step'] == 'roll':
            room.act({'roll': true});
          case 'ludo' when g['turn'] == me.id && g['step'] == 'move':
            room.act({'i': (g['can'] as List).first});
          case 'rps' when g['show'] != true:
            room.act({'h': r.nextInt(3)});
          case 'bingo' when g['setup'] == true:
            room.act({'ready': true});
          case 'bingo' when g['turn'] == me.id:
            room.act({'n': (g['board'] as List).cast<int>().firstWhere((n) => !(g['called'] as List).contains(n))});
          case 'doodle' when g['step'] == 'draw':
            room.act({
              's': [
                5,
                30,
                for (var i = 0; i < 40; i++) ...[500 + (300 * cos(i / 6)).round(), 500 + (300 * sin(i / 6)).round()],
              ],
            });
          case 'doodle' when g['step'] == 'vote':
            room.act({'vote': (g['options'] as List).firstWhere((o) => o != me.id, orElse: () => me.id)});
        }
      });
    }

    room.match.addListener(() {
      final m = room.match.value;
      if (m != null) log('match ${m.kind} round ${m.round} ${m.phase.name} wins ${m.wins.values.toList()}');
      turn();
    });
    Future<void>.delayed(const Duration(seconds: 4), () => room.say('text', 'Hello from the PC'));
    await Future<void>.delayed(Duration(seconds: secs));
    await room.leave();
  }, timeout: const Timeout(Duration(minutes: 5)));
}
