import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/games/game.dart';
import 'package:toli/net/link.dart';
import 'package:toli/net/room.dart';

import 'net_util.dart';

void main() {
  test('join, play a round, chat both ways', () async {
    final h = await hostOn(48101)
      ..chatFirst = true;
    final g = GuestRoom(person('Host'), hub(), h.code, dials: [dialTo(48101)]);
    expect(await g.join(), isTrue);
    await until(() => g.players.value.length == 2);
    expect(g.players.value.last.name, 'Host2', reason: 'same names are told apart');
    expect(g.chatFirst, isTrue, reason: 'a room made for talking opens on the chat for guests too');

    expect(h.start('ttt', 1, {}, [h.me.id, g.me.id]), isNull);
    expect(h.chatFirst, isFalse, reason: 'late guests land in the game');
    await until(() => g.match.value?.phase == Phase.play && h.match.value?.phase == Phase.play);
    final errors = <String>[];
    g.notices.listen((n) => n.kind == 'error' ? errors.add(n.text) : null);
    g.act({'i': 0});
    await until(() => errors.isNotEmpty, 'guest is told it is not their turn');
    for (final (r, i) in [(h, 0), (g, 3), (h, 1), (g, 4), (h, 2)]) {
      final before = h.match.value!.j.toString();
      r.act({'i': i});
      await until(() => h.match.value!.j.toString() != before);
      await until(() => '${g.match.value!.g!['board']}' == '${h.match.value!.g!['board']}');
    }
    await until(() => g.match.value!.phase == Phase.matchEnd);
    expect(g.match.value!.champs, [h.me.id]);

    h.say('text', 'gg');
    g.say('text', 'rematch?');
    g.say('sticker', 3);
    await until(() => h.chat.items.length == 3 && g.chat.items.length == 3 && !g.chat.items.any((m) => m.pending));
    expect([for (final m in g.chat.items) m.id], [for (final m in h.chat.items) m.id]);

    final heard = <String>[];
    h.signals.listen((s) => heard.add('host ${s.$1 == g.me.id} ${s.$2['s']}'));
    g.signals.listen((s) => heard.add('guest ${s.$1 == h.me.id} ${s.$2['s']}'));
    g.signal('*', {'k': 'snd', 's': 'bhains'});
    h.signal('*', {'k': 'snd', 's': 'king'});
    await until(() => heard.length == 2);
    expect(heard.toSet(), {'host true bhains', 'guest true king'}, reason: 'a sound reaches the others once');

    await g.leave();
    await until(() => h.players.value.length == 1, 'leaving frees the seat at once');
    await h.leave();
  });

  test('a room opened again keeps its code, its chat and its people', () async {
    final h = await hostOn(48107);
    final g = GuestRoom(person('Asha'), hub(), h.code, dials: [dialTo(48107)]);
    expect(await g.join(), isTrue);
    h.say('text', 'one');
    await until(() => g.chat.items.length == 1);
    g.say('text', 'two');
    await until(() => h.chat.items.length == 2);
    final saved = [for (final m in h.chat.items) (ChatMsg.parse(m.toJson())!, h.player(m.from)!)];
    final code = h.code;
    await g.leave();
    await h.leave();

    final again = HostRoom(h.me, hub(), port: 48107)..code = code;
    again.restore(saved);
    expect(await again.open(), isTrue);
    expect(again.code, code, reason: 'old invites still work');
    expect(again.player(g.me.id)?.name, 'Asha', reason: 'old messages keep their name');
    final back = GuestRoom(g.me, hub(), code, dials: [dialTo(48107)]);
    expect(await back.join(), isTrue);
    await until(() => back.chat.items.length == 2);
    back.say('text', 'three');
    await until(() => again.chat.items.length == 3 && !back.chat.items.any((m) => m.pending));
    expect([for (final m in again.chat.items) m.body], ['one', 'two', 'three']);
    expect(again.chat.items.last.seq, greaterThan(again.chat.items[1].seq));
    await back.leave();
    await again.leave();
  });

  test('dropped guest gets the same seat, the game and missed chat back', () async {
    final h = await hostOn(48102);
    final lines = <WebSocket>[];
    final g = GuestRoom(person('Asha'), hub(), h.code, dials: [dialTo(48102, lines)]);
    await g.join();
    h.start('ttt', 3, {}, [h.me.id, g.me.id]);
    await until(() => g.match.value?.phase == Phase.play);
    await lines.last.close();
    await until(() => g.net.value == Net.reconnecting);
    h.say('text', 'you there?');
    g.say('text', 'typed while offline');
    h.act({'i': 4});
    await until(() => g.net.value == Net.live, 'reconnect');
    await until(() => g.chat.items.length == 2 && h.chat.items.length == 2);
    await until(() => (g.match.value!.g!['board'] as List)[4] == 0);
    expect(h.players.value, hasLength(2));
    expect(h.players.value.last.online, isTrue);
    await h.leave();
    await until(() => g.net.value == Net.closed, 'guest hears the room close');
    await g.leave();
  });

  test('seat is freed after the hold, and the match ends for two', () async {
    final h = await hostOn(48103, hold: const Duration(milliseconds: 400));
    final lines = <WebSocket>[];
    var up = true;
    final d = dialTo(48103, lines);
    final g = GuestRoom(person('Asha'), hub(), h.code, dials: [(k) => up ? d(k) : Future<Link?>.value()]);
    await g.join();
    h.start('ttt', 3, {}, [h.me.id, g.me.id]);
    await until(() => h.match.value?.phase == Phase.play);
    up = false;
    await lines.last.close();
    await until(() => h.players.value.length == 1);
    expect(h.match.value!.phase, Phase.matchEnd);
    expect(h.match.value!.champs, [h.me.id]);
    await g.leave();
    await h.leave();
  });

  test('strangers, copycats, extra players and kicked players stay out', () async {
    final h = await hostOn(48104);
    final g = GuestRoom(person('Asha'), hub(), h.code, dials: [dialTo(48104)]);
    await g.join();
    final wrong = GuestRoom(person('Eve'), hub(), h.code == '22222222' ? '33333333' : '22222222', dials: [dialTo(48104)]);
    expect(await wrong.join(), isFalse);
    final copy = GuestRoom(Player(g.me.id, 'Eve', look), hub(), h.code, dials: [dialTo(48104)]);
    expect(await copy.join(), isFalse);
    expect(copy.ended, contains('already in the room'));
    expect(g.net.value, Net.live);
    for (var i = 0; i < 6; i++) {
      expect(h.addBot('Bablu', look, i % 3), isNull);
    }
    expect(h.addBot('Bablu', look, 0), isNotNull);
    final late = GuestRoom(person('Late'), hub(), h.code, dials: [dialTo(48104)]);
    expect(await late.join(), isFalse);
    expect(late.ended, contains('full'));
    h.kick(g.me.id);
    await until(() => g.net.value == Net.closed);
    expect(await GuestRoom(g.me, hub(), h.code, dials: [dialTo(48104)]).join(), isFalse);
    await h.leave();
  });

  test('eight at a doodle table: everyone sees every drawing', () async {
    final h = await hostOn(48105);
    final gs = [
      for (var i = 0; i < 4; i++) GuestRoom(person('P$i'), hub(), h.code, dials: [dialTo(48105)]),
    ];
    expect(await Future.wait(gs.map((g) => g.join())), everyElement(isTrue));
    final all = <Room>[h, ...gs];
    h.start('doodle', 1, {'secs': 30}, [for (final r in all) r.me.id]);
    await until(() => all.every((r) => r.match.value?.g?['step'] == 'pick'));
    expect(gs.first.match.value!.g!.containsKey('ideas'), isFalse);
    h.act({'word': 'Mango'});
    await until(() => all.every((r) => r.match.value?.g?['word'] == 'Mango'));
    for (final (i, r) in all.indexed) {
      r.act({
        's': [i, 16, 10, 10, 900, 100 * i],
      });
      r.act({'done': true});
    }
    await until(() => all.every((r) => r.match.value?.g?['step'] == 'vote'));
    await until(() => all.every((r) => r.art.length == 5));
    expect(gs.last.art[gs.last.match.value!.artKey(h.me.id)], [
      [0, 16, 10, 10, 900, 0],
    ]);
    for (final r in all) {
      r.act({'vote': r == h ? gs.first.me.id : h.me.id});
    }
    await until(() => all.every((r) => r.match.value!.phase == Phase.matchEnd));
    expect(gs.last.match.value!.champs, [h.me.id]);
    for (final r in all.reversed) {
      await r.leave();
    }
  });

  test('Wi-Fi coming back is noticed while the internet route still hangs', () async {
    final h = await hostOn(48106);
    var tries = 0;
    final near = dialTo(48106);
    final g = GuestRoom(
      person('Asha'),
      hub(),
      h.code,
      dials: [(k) => ++tries < 3 ? Future<Link?>.value() : near(k), (k) => Future<Link?>.delayed(const Duration(seconds: 20))],
    );
    final sw = Stopwatch()..start();
    expect(await g.join(), isTrue);
    expect(sw.elapsed, lessThan(const Duration(seconds: 6)));
    await g.leave();
    await h.leave();
  });
}
