import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/app.dart';
import 'package:toli/net/bell.dart';
import 'package:toli/net/broker.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/lobby.dart';
import 'package:toli/net/relay.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/rooms.dart';

import 'net_util.dart';

/// Just enough of a broker to pass packets around, in this computer.
class TinyBroker {
  TinyBroker._(this._s);
  final ServerSocket _s;
  final Map<Socket, Set<String>> _subs = {};
  final List<Uint8List> passed = [];

  static Future<TinyBroker> start() async {
    final t = TinyBroker._(await ServerSocket.bind('127.0.0.1', 0));
    t._s.listen(t._serve);
    return t;
  }

  Broker get client => Broker('tiny', 0, connect: () => Socket.connect('127.0.0.1', _s.port));
  int get lines => _subs.length;
  void cut() => _subs.keys.toList().forEach((s) => s.destroy());

  static List<int> _pack(int type, List<int> body) {
    final out = [type];
    var n = body.length;
    do {
      out.add(n > 127 ? n & 127 | 128 : n);
      n >>= 7;
    } while (n > 0);
    return [...out, ...body];
  }

  void _serve(Socket s) {
    _subs[s] = {};
    s.done.ignore();
    var b = <int>[];
    s.listen(
      (d) {
        b.addAll(d);
        while (b.length > 1) {
          var n = 0, i = 1, shift = 0;
          while (i < b.length) {
            n |= (b[i] & 127) << shift;
            shift += 7;
            if (b[i++] < 128) break;
          }
          if (b.length < i + n) return;
          final type = b[0] >> 4, p = b.sublist(i, i + n);
          b = b.sublist(i + n);
          String text(int at) => utf8.decode(p.sublist(at + 2, at + 2 + (p[at] << 8 | p[at + 1])));
          if (type == 1) s.add(_pack(0x20, [0, 0]));
          if (type == 8) {
            _subs[s]!.add(text(2));
            s.add(_pack(0x90, [p[0], p[1], 0]));
          }
          if (type == 10) _subs[s]!.remove(text(2));
          if (type == 12) s.add(const [0xD0, 0]);
          if (type == 3) {
            passed.add(Uint8List.fromList(p));
            final topic = text(0), any = '${topic.substring(0, topic.lastIndexOf('/') + 1)}+';
            for (final e in _subs.entries) {
              if (e.value.contains(topic) || e.value.contains(any)) e.key.add(_pack(0x30, p));
            }
          }
        }
      },
      onError: (_) {},
      onDone: () => _subs.remove(s),
    );
  }

  Future<void> stop() async {
    cut();
    await _s.close();
  }
}

void main() {
  late TinyBroker tiny;
  setUp(() async => tiny = await TinyBroker.start());
  tearDown(() => tiny.stop());

  test('with no direct line at all, two phones meet and play through a broker, and it reads nothing', () async {
    final b = [tiny.client], dead = [Broker('x', 1, connect: () => Socket.connect('127.0.0.1', 1))];
    BrokerDoor? door;
    final h = HostRoom(
      person('Host'),
      hub(),
      port: 48291,
      door: (k, on) => (door = BrokerDoor(k, on, brokers: [...dead, ...b])).open(),
      stopDoor: () => door?.close(),
    );
    expect(await h.open(), isTrue);
    await until(() => h.webUp);
    final g = GuestRoom(
      person('Asha'),
      hub(),
      h.code,
      dials: [
        (k) => brokerDial(k, brokers: [...dead, tiny.client]),
      ],
    );
    expect(await g.join(), isTrue);
    h.say('text', 'mango lassi ' * 100);
    g.say('text', 'typed on the other side');
    await until(() => g.chat.items.length == 2 && h.chat.items.length == 2);
    expect(tiny.passed.any((p) => latin1.decode(p).contains('mango')), isFalse);

    // The broker drops everyone: the guest walks back in by itself.
    tiny.cut();
    await until(() => g.net.value == Net.reconnecting);
    await until(() => g.net.value == Net.live, 'back through the broker', 15);
    expect(h.players.value, hasLength(2));

    // A new code: the old door closes for strangers, the guest inside stays.
    final old = h.code;
    expect(await h.renew(), isTrue);
    await until(() => g.code == h.code);
    h.say('text', 'still here?');
    await until(() => g.chat.items.length == 3);
    expect(await brokerDial(await RoomKeys.derive(old), brokers: [tiny.client]), isNull);

    await h.leave();
    await until(() => g.net.value == Net.closed, 'the guest hears the room close');
    await g.leave();
    await until(() => tiny.lines == 0, 'no line stays open');
  });

  test('a guest who is early waits at the door until the host opens', () async {
    final code = newCode(), b = tiny.client;
    final g = GuestRoom(
      person('Asha'),
      hub(),
      code,
      dials: [
        (k) => brokerDial(k, brokers: [tiny.client]),
      ],
      patience: const Duration(seconds: 40),
    );
    final joined = g.join();
    var knocks = 0;
    final bell = Bell('1234567890', onPing: (_) {}, brokers: [b]);
    await bell.watch(code, () => knocks++);
    await until(() => knocks > 0, 'the closed room hears the knock');
    bell.stop();
    BrokerDoor? door;
    final h = HostRoom(
      person('Host'),
      hub(),
      port: 48292,
      door: (k, on) => (door = BrokerDoor(k, on, brokers: [b])).open(),
      stopDoor: () => door?.close(),
    )..code = code;
    await h.open();
    expect(await joined.timeout(const Duration(seconds: 8)), isTrue);
    await g.leave();
    await h.leave();
  });

  test('a ping reaches a phone by its number, once, and says when nobody is there', () async {
    final got = <Ping>[], n = newNumber(), me = person('Kabir')..no = newNumber();
    expect(cleanNumber(prettyNumber(n)), n);
    for (final bad in ['', '0123456789', '12345', 'abcdefghij', null, 5]) {
      expect(cleanNumber(bad), isNull);
    }
    final bell = Bell(n, onPing: got.add, brokers: [tiny.client]);
    await bell.start();
    expect(await Bell.ring(n, me, 'K7M29QXA', brokers: [tiny.client]), isTrue);
    expect((got.single.from.name, got.single.from.no, got.single.code), ('Kabir', me.no, 'K7M29QXA'));
    bell.stop();
    expect(await Bell.ring(n, me, 'K7M29QXA', brokers: [tiny.client]), isFalse);
    expect(got, hasLength(1));
  });

  test('everyone with Toli open sees each other, who is busy, and who has gone', () async {
    final rung = <Ping>[];
    final asha = person('Asha')..no = newNumber(), kabir = person('Kabir')..no = newNumber();
    Lobby lobby(Player p, void Function(Ping) onPing) => Lobby(() => p, onPing: onPing, brokers: [tiny.client], every: const Duration(milliseconds: 700));
    final a = lobby(asha, rung.add), b = lobby(kabir, (_) {});
    await a.start();
    await until(() => a.up.value, 'the line stands');
    expect(a.people.value, isEmpty, reason: 'not oneself');
    await b.start();
    await until(() => a.people.value.length == 1 && b.people.value.length == 1, 'both see each other');
    final seen = b.people.value.single;
    expect((seen.who.name, seen.who.no, seen.busy), ('Asha', a.number, false));
    expect([seen.who.no, seen.who.id], isNot(anyOf(contains(asha.no), contains(asha.id))), reason: 'neither the tag nor the id gets out');
    a.busy = true;
    await until(() => b.people.value.single.busy, 'busy shows');

    // Rung by the number of this visit, and a no comes back.
    var no = 0;
    expect(await Bell.ring(seen.who.no!, kabir, 'B4C5D6E7', brokers: [tiny.client]), isFalse, reason: 'a call that is not sealed for them does not count');
    // Everyone can work out the key of that number. The code stays shut all the same.
    final read = <Map<String, dynamic>>[], spy = Relay(await RoomKeys.derive('number ${seen.who.no}'), web: false, brokers: [tiny.client]);
    await spy.listen('bell', read.add);
    expect(await Bell.ring(seen.who.no!, kabir, 'K7M29QXA', brokers: [tiny.client], half: seen.half, onNo: () => no++), isTrue);
    await until(() => read.isNotEmpty, 'the spy reads along');
    expect('$read', isNot(anyOf(contains('K7M29QXA'), contains('Kabir'))));
    spy.close();
    expect((rung.single.from.name, rung.single.code), ('Kabir', 'K7M29QXA'));
    rung.single.no();
    await until(() => no > 0, 'the no arrives');

    // One says goodbye, one just vanishes.
    a.stop();
    await until(() => b.people.value.isEmpty, 'gone at once');
    final keys = await RoomKeys.derive('everyone with toli open'), wild = Relay(keys, web: false, brokers: [tiny.client]);
    await wild.listen('x', (_) {});
    for (final bad in <Map<String, dynamic>>[
      {
        'no': '12',
        'id': randomId(),
        'name': 'X',
        'look': [1, 1, 1, 1, 0],
      },
      {
        'no': newNumber(),
        'id': '../x',
        'name': 'X',
        'look': [1, 1, 1, 1, 0],
      },
      {
        'no': newNumber(),
        'id': randomId(),
        'name': '',
        'look': [1, 1, 1, 1, 0],
      },
      {
        'no': newNumber(),
        'id': randomId(),
        'name': 'X',
        'look': [1, 1],
      },
      {
        'no': newNumber(),
        'id': randomId(),
        'name': 'X',
        'look': [1, 1, 1, 1, 0],
        'half': 'short',
      },
      {
        'no': newNumber(),
        'id': randomId(),
        'name': 'Ghost',
        'look': [1, 1, 1, 1, 0],
        'half': seen.half,
      },
    ]) {
      await wild.post('here', bad);
    }
    await until(() => b.people.value.length == 1, 'only the good one');
    expect(b.people.value.single.who.name, 'Ghost');
    await until(() => b.people.value.isEmpty, 'who falls silent is gone');
    wild.close();
    b.stop();
    expect(b.up.value, isFalse);
    expect(b.people.value, isEmpty);
  });

  test('two who look alike are asked at once: one comes, one says no, and each shows on its own', () async {
    final real = [...Broker.all];
    Broker.all
      ..clear()
      ..add(tiny.client);
    addTearDown(
      () => Broker.all
        ..clear()
        ..addAll(real),
    );
    final h = HostRoom(person('Host'), hub(), port: 48293, door: (k, on) => BrokerDoor(k, on, brokers: [Broker.all.single]).open())..code = 'M7K29QXA';
    currentRoom.value = h;
    await h.open();
    final guests = <GuestRoom>[];
    Lobby near(String name, void Function(Ping) on) => Lobby(() => person(name), onPing: on, brokers: [tiny.client]);
    final ravi = near('Ravi', (p) async {
      final g = GuestRoom(
        person('Ravi'),
        hub(),
        p.code,
        dials: [
          (k) => brokerDial(k, brokers: [tiny.client]),
        ],
        patience: const Duration(seconds: 20),
      );
      guests.add(g);
      await g.join();
    });
    void Function()? no;
    final meena = near('Meena', (p) => no = p.no), me = near('Host', (_) {});
    for (final l in [ravi, meena, me]) {
      await l.start();
    }
    await until(() => me.people.value.length == 2, 'both are there');
    for (final n in me.people.value) {
      unawaited(callFriend(h, n.who, half: n.half));
    }
    expect(ringing.value.keys, {ravi.number, meena.number}, reason: 'both ring');
    await until(() => h.players.value.length == 2 && !ringing.value.containsKey(ravi.number), 'Ravi is in, and his card is gone');
    await until(() => no != null && ringing.value[meena.number]?.text == 'It rings. Waiting for a yes', 'Meena is still waited for');
    no!();
    await until(() => ringing.value[meena.number]?.on == false, 'her no shows');
    expect(ringing.value[meena.number]!.text, 'Cannot play right now');
    stopRinging(meena.number);
    expect(ringing.value, isEmpty);
    currentRoom.value = null;
    for (final l in [ravi, meena, me]) {
      l.stop();
    }
    for (final g in guests) {
      await g.leave();
    }
    await h.leave();
  });

  test('a tag link names a friend, and only checked things come out of it', () {
    final me = person('Deepak')..no = '1144500967';
    for (final text in [tagLink(me), 'Deepak wants you\n${tagLink(me)}\n\nTag: 114 450 0967', 'toli://join/${tagLink(me).split('#').last}']) {
      final p = parseTag(text)!;
      expect((p.no, p.name, '${p.look}'), (me.no, 'Deepak', '${me.look}'), reason: text);
      expect(parseCode(text), isNull, reason: 'not taken for a room');
    }
    me.name = 'दीपक';
    expect(parseTag(tagLink(me))!.name, 'दीपक');
    expect((parseTag('114 450 0967')!.no, parseTag('114 450 0967')!.name), (me.no, 'Friend'));
    expect(parseTag('$site/#tag=1144500967&n=%E0%A4&l=99-x')!.name, 'Friend', reason: 'a broken name does no harm');
    for (final bad in ['', 'hello', '$site/#K7M29QXA', '$site/#tag=0144500967', '$site/#tag=11445009671', 'https://evil.example/#tag=1144500967']) {
      expect(parseTag(bad), isNull, reason: bad);
    }
  });

  test('who is added by tag learns of it, and both know each other', () async {
    final met = <Player>[], n = newNumber(), asha = person('Asha')..no = n, me = person('Kabir')..no = newNumber();
    expect(await Bell.hello(n, me, brokers: [tiny.client]), isNull, reason: 'nobody there yet');
    final bell = Bell(n, onPing: (_) => fail('not a ping'), me: () => asha, onHello: met.add, brokers: [tiny.client]);
    await bell.start();
    final p = await Bell.hello(n, me, brokers: [tiny.client]);
    expect((p?.name, p?.no), ('Asha', n));
    expect((met.single.name, met.single.no), ('Kabir', me.no));
    bell.stop();
  });

  test('the two phones may show different times', () async {
    final keys = await RoomKeys.derive('K7M29QXA');
    final a = Relay(keys, web: false, brokers: [tiny.client]), b = Relay(keys, web: false, brokers: [tiny.client]);
    final notes = <Map<String, dynamic>>[];
    expect(await a.listen('host', notes.add), isTrue);
    await b.listen('x', (_) {});
    expect(await b.post('host', {'n': 1}), isTrue);
    await until(() => notes.isNotEmpty);
    expect(notes.single['n'], 1);
    a.close();
    b.close();
  });
}
