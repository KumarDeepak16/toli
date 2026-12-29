import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/net/bell.dart';
import 'package:toli/net/broker.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/relay.dart';
import 'package:toli/net/room.dart';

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
