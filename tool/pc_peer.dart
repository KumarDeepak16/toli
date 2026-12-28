// Plays Toli from a computer against a phone or emulator on the same network.
//   flutter test tool/pc_peer.dart --dart-define=CODE=K7M29QXA --dart-define=AT=127.0.0.1   join a room
//   flutter test tool/pc_peer.dart                                                         open a room
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/post.dart';
import 'package:toli/core/wav.dart';
import 'package:toli/games/arcade.dart';
import 'package:toli/games/game.dart';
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
      final h = HostRoom(me, files);
      log('open: ${await h.open()} code ${h.code}');
      room = h;
    } else {
      final g = GuestRoom(
        me,
        files,
        code,
        dials: [
          (k) => lanDial(k, extra: [at]),
        ],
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
    final post = SoundPost(room, keep: Directory.systemTemp.createTempSync('toli_tapes_'));
    var rewind = '';

    /// Rewind has no turns: sends a tape, hears the other one, guesses, and answers no and then yes.
    /// SONG is a mono 16 bit WAV.
    Future<void> sing(MatchView m, Json g) async {
      final last = (g['last'] as Map), mine = last[me.id] as List?, other = last.entries.where((e) => e.key != me.id).firstOrNull;
      final now = '${m.round}${g['step']}$last${(g['sent'] as List).contains(me.id)}';
      if (now == rewind) return;
      rewind = now;
      await Future<void>.delayed(const Duration(seconds: 2));
      if (g['step'] == 'sing') {
        if ((g['sent'] as List).contains(me.id)) return;
        final song = Wav.parse(File(const String.fromEnvironment('SONG')).readAsBytesSync())!;
        return room.act({'tape': post.keepTape(song.reversed())});
      }
      if (other != null && (other.value as List)[1] == null) {
        final ok = (g['used'] as Map)[other.key] == 2;
        log('heard the guess "${(other.value as List)[0]}", answer $ok');
        room.act({'ok': ok});
      }
      if (mine == null) {
        final f = await post.tape(g['of'] as String, g['tape'] as String), w = f == null ? null : Wav.parse(f.readAsBytesSync());
        log('tape ${w == null ? 'did not arrive' : '${w.length.inMilliseconds} ms, silent ${w.silent}'}');
        room.act({'guess': 'Kesariya'});
      }
    }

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
            room.act({'score': n = min(Arcade.lap, n + (m.kind == 'hexgl' ? 9 : 25)), 'over': Arcade.races.contains(m.kind) && n == Arcade.lap});
          });
        }
        return;
      }
      if (m.kind == 'ulta') {
        sing(m, g);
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
          case 'ludo' when g['turn'] == me.id && g['step'] == 'roll':
            room.act({'roll': true});
          case 'ludo' when g['turn'] == me.id && g['step'] == 'move':
            room.act({'i': (g['can'] as List).first});
          case 'guess' when g['turn'] == me.id:
            room.act({'n': ((g['low'] as int) + (g['high'] as int)) ~/ 2});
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
