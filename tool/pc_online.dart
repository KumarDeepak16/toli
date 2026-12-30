// A stranger under Online, on the real public brokers.
//   flutter test tool/pc_online.dart --dart-define=DO=yes    waits to be asked, then joins
//   flutter test tool/pc_online.dart --dart-define=DO=no     waits to be asked, then says no
//   flutter test tool/pc_online.dart --dart-define=DO=call --dart-define=TO=#49   asks that one, never anyone else
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/net/bell.dart';
import 'package:toli/net/broker.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/lobby.dart';
import 'package:toli/net/room.dart';

final _clock = Stopwatch()..start();
void log(Object o) => stdout.writeln('[online ${(_clock.elapsedMilliseconds / 1000).toStringAsFixed(1)}] $o');

void main() {
  test('stranger', () async {
    const act = String.fromEnvironment('DO', defaultValue: 'yes'), name = String.fromEnvironment('NAME', defaultValue: 'Ravi');
    const to = String.fromEnvironment('TO');
    const secs = int.fromEnvironment('SECS', defaultValue: 60);
    final me = Player(randomId(), name, [10, 1, 0, 1, 0]);
    final files = FileHub(Directory.systemTemp.createTempSync('toli_online_'));
    Room? room;
    void follow(Room r) {
      room = r;
      r.players.addListener(() => log('players ${[for (final p in r.players.value) '${p.name} tag:${p.no}']}'));
      r.net.addListener(() => log('net ${r.net.value.name}'));
      r.match.addListener(() => log('match ${r.match.value?.kind} ${r.match.value?.phase.name}'));
    }

    final lobby = Lobby(
      () => me,
      onPing: (p) async {
        log('asked by ${p.from.name} into ${p.code}, tag sent: ${p.from.no}');
        await Future<void>.delayed(const Duration(seconds: 3));
        if (act == 'no') return p.no();
        final g = GuestRoom(me, files, p.code, dials: [brokerDial], patience: const Duration(seconds: 40));
        follow(g);
        log('joined ${await g.join()} ${g.ended}');
      },
    );
    lobby.up.addListener(() => log('line ${lobby.up.value}'));
    var called = false;
    lobby.people.addListener(() async {
      log('sees ${[for (final n in lobby.people.value) '${n.who.name}${n.busy ? ' (busy)' : ''}']}');
      final free = lobby.people.value.where((n) => !n.busy && markOf(n.who.no!) == to).firstOrNull;
      if (act != 'call' || called || free == null) return;
      called = true;
      final h = HostRoom(me, files, door: (k, on) => BrokerDoor(k, on).open());
      follow(h);
      await h.open();
      log('rings: ${await Bell.ring(free.who.no!, me, h.code, half: free.half, onNo: () => log('heard a no'))}');
    });
    await lobby.start();
    await Future<void>.delayed(const Duration(seconds: secs));
    lobby.stop();
    await room?.leave();
    await Future<void>.delayed(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
