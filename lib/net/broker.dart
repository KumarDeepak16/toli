import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'code.dart';
import 'link.dart';

typedef OnPacket = void Function(String topic, Uint8List data);

/// One public MQTT 3.1.1 broker, spoken to over TLS with just the few packets Toli needs.
/// Everything that passes is sealed before it gets here, so a broker sees random names, sizes and
/// times, never a word. The line opens with the first topic and closes with the last.
class Broker {
  Broker(this.host, this.port, {this.connect});
  final String host;
  final int port;

  /// Another way to connect, for tests.
  final Future<Socket> Function()? connect;

  static final all = [Broker('broker.hivemq.com', 8883), Broker('broker.emqx.io', 8883), Broker('test.mosquitto.org', 8886)];

  /// True when any of them answers, which also says that this phone is online.
  static bool get online => all.any((b) => b.up);

  static const _maxPacket = 1 << 20, _beatEvery = Duration(seconds: 10), _deadAfter = Duration(seconds: 24);

  final Map<String, List<OnPacket>> _topics = {};
  final Map<String, Completer<void>> _wait = {};
  final Map<int, String> _asked = {};

  /// Runs when the line breaks: what was on its way is lost.
  final Set<void Function()> onDown = {};
  Socket? _line;
  bool up = false, _running = false;
  int _packet = 0;
  Completer<void> _nudge = Completer();

  /// Hears [topic], where a last part of `+` stands for any name. True once the broker has it.
  Future<bool> listen(String topic, OnPacket on) {
    final known = _topics[topic];
    (_topics[topic] ??= []).add(on);
    final c = _wait[topic] ??= Completer();
    if (known == null && up) _subscribe(topic);
    if (!_running) {
      _running = true;
      unawaited(_run());
    } else if (!_nudge.isCompleted) {
      _nudge.complete();
    }
    return c.future.then((_) => true).timeout(const Duration(seconds: 9), onTimeout: () => false);
  }

  void drop(String topic, OnPacket on) {
    final all = _topics[topic]?..remove(on);
    if (all == null || all.isNotEmpty) return;
    _topics.remove(topic);
    _wait.remove(topic);
    if (up) _write(0xA2, [..._id(), ..._text(topic)]);
    if (_topics.isEmpty) {
      _write(0xE0, const []);
      up = false;
      // Goodbyes still leave.
      if (_line case final line?) line.flush().whenComplete(line.destroy).ignore();
      if (!_nudge.isCompleted) _nudge.complete();
    }
  }

  /// False when this broker is out of reach right now.
  bool send(String topic, List<int> data) {
    if (!up) return false;
    _write(0x30, [..._text(topic), ...data]);
    return up;
  }

  static List<int> _text(String s) {
    final b = utf8.encode(s);
    return [b.length >> 8, b.length & 255, ...b];
  }

  List<int> _id() {
    _packet = _packet % 65535 + 1;
    return [_packet >> 8, _packet & 255];
  }

  void _subscribe(String topic) {
    final id = _id();
    _asked[_packet] = topic;
    _write(0x82, [...id, ..._text(topic), 0]);
  }

  void _write(int type, List<int> body) {
    final head = [type];
    var n = body.length;
    do {
      head.add(n > 127 ? n & 127 | 128 : n);
      n >>= 7;
    } while (n > 0);
    try {
      _line?.add(Uint8List.fromList([...head, ...body]));
    } on StateError {
      // The line is closing. The reader notices.
    }
  }

  Future<void> _run() async {
    var wait = 1;
    while (_topics.isNotEmpty) {
      Timer? beat;
      try {
        final line = _line = await (connect?.call() ?? SecureSocket.connect(host, port)).timeout(const Duration(seconds: 8));
        line.done.ignore();
        line.setOption(SocketOption.tcpNoDelay, true);
        _write(0x10, [..._text('MQTT'), 4, 2, 0, 60, ..._text('toli${randomId(8)}')]);
        var heard = DateTime.now();
        final born = heard;
        beat = Timer.periodic(_beatEvery, (_) => DateTime.now().difference(heard) > _deadAfter || !up ? line.destroy() : _write(0xC0, const []));
        var rest = Uint8List(0);
        await for (final part in line) {
          heard = DateTime.now();
          rest = rest.isEmpty
              ? part
              : (Uint8List(rest.length + part.length)
                  ..setAll(0, rest)
                  ..setAll(rest.length, part));
          rest = _read(rest);
        }
        if (DateTime.now().difference(born) > const Duration(seconds: 20)) wait = 1;
      } on Exception {
        // Out of reach. Tried again below.
      }
      beat?.cancel();
      final was = up;
      up = false;
      _line = null;
      _asked.clear();
      if (was) onDown.toList().forEach((f) => f());
      if (_topics.isEmpty) break;
      // Somebody who starts to listen does not have to wait for the pause to end.
      _nudge = Completer();
      await Future.any([_nudge.future, Future<void>.delayed(Duration(seconds: wait))]);
      wait = (wait * 2).clamp(1, 20);
    }
    _running = false;
  }

  /// Takes all whole packets off the front and gives back what is left.
  Uint8List _read(Uint8List b) {
    var at = 0;
    while (true) {
      var n = 0, shift = 0, i = at + 1, whole = false;
      while (i < b.length && shift < 28) {
        n |= (b[i] & 127) << shift;
        shift += 7;
        if (b[i++] < 128) {
          whole = true;
          break;
        }
      }
      if (n > _maxPacket || !whole && shift >= 28) throw const FormatException('Not a broker');
      if (!whole || i + n > b.length) return Uint8List.sublistView(b, at);
      _take(b[at], Uint8List.sublistView(b, i, i + n));
      at = i + n;
    }
  }

  void _take(int type, Uint8List p) {
    switch (type >> 4) {
      case 2:
        if (p.length < 2 || p[1] != 0) throw const FormatException('Refused');
        up = true;
        _topics.keys.toList().forEach(_subscribe);
      case 9:
        if (p.length < 3 || p[2] == 128) return;
        final c = _wait[_asked.remove(p[0] << 8 | p[1])];
        if (c != null && !c.isCompleted) c.complete();
      case 3:
        if (p.length < 2) return;
        // Only plain messages are asked for, so there is no packet number to skip.
        final n = p[0] << 8 | p[1];
        if (type & 6 != 0 || p.length < 2 + n) return;
        final topic = utf8.decode(Uint8List.sublistView(p, 2, 2 + n), allowMalformed: true);
        final data = Uint8List.fromList(Uint8List.sublistView(p, 2 + n));
        final any = '${topic.substring(0, topic.lastIndexOf('/') + 1)}+';
        for (final on in [...?_topics[topic], ...?_topics[any]]) {
          on(topic, data);
        }
    }
  }
}

/// A pipe between two phones through a broker, for when no direct way exists. An empty
/// packet says goodbye, a single byte is a knock or its answer, the rest is the pipe.
class BrokerLink implements Link {
  BrokerLink(this._b, this._out, this._bye) {
    _b.onDown.add(close);
  }
  final Broker _b;
  final String _out;
  final void Function() _bye;
  final _in = StreamController<Uint8List>();
  bool _closed = false;

  @override
  bool get relayed => true;

  @override
  Stream<Uint8List> get incoming => _in.stream;

  void take(Uint8List data) {
    if (data.isEmpty) {
      close();
    } else if (data.length > 1 && !_closed) {
      _in.add(data);
    }
  }

  @override
  void send(Uint8List data) {
    if (!_closed && !_b.send(_out, data)) close();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _b
      ..onDown.remove(close)
      ..send(_out, const []);
    _bye();
    unawaited(_in.close());
  }
}

String _base(RoomKeys k) => 'toli/${k.topic}';
final _sid = RegExp(r'^[0-9a-f]{16}$');

/// Guest side: knocks at every broker, and goes through the first one where the host answers.
Future<Link?> brokerDial(RoomKeys keys, {List<Broker>? brokers}) async {
  final sid = randomId(8), all = brokers ?? Broker.all, base = _base(keys);
  final up = '$base/up/$sid', down = '$base/down/$sid', found = Completer<Link?>();
  final ears = <Broker, OnPacket>{};
  for (final b in all) {
    BrokerLink? link;
    void hear(String _, Uint8List data) {
      if (link != null) return link!.take(data);
      if (data.length != 1 || found.isCompleted) return;
      found.complete(link = BrokerLink(b, up, () => b.drop(down, hear)));
    }

    ears[b] = hear;
    unawaited(b.listen(down, hear).then((ok) => ok && !found.isCompleted ? b.send(up, const [1]) : null));
  }
  final again = Timer.periodic(const Duration(milliseconds: 1500), (_) {
    for (final b in all) {
      b.send(up, const [1]);
    }
  });
  final got = await found.future.timeout(const Duration(seconds: 12), onTimeout: () => null);
  // Too late from here on, for whoever still answers.
  if (!found.isCompleted) found.complete(null);
  again.cancel();
  for (final MapEntry(key: b, value: hear) in ears.entries) {
    if (got is! BrokerLink || got._b != b) b.drop(down, hear);
  }
  return got;
}

/// Host side: answers knocks and turns each guest into a [Link].
class BrokerDoor {
  BrokerDoor(RoomKeys keys, this.onLink, {List<Broker>? brokers}) : _top = _base(keys), _all = brokers ?? Broker.all;
  final String _top;
  final List<Broker> _all;
  final void Function(Link) onLink;
  final Map<Broker, OnPacket> _ears = {};
  final Map<(Broker, String), BrokerLink> _links = {};

  /// Hears knocks only, for a room that is not open. [onKnock] may run many times for one guest.
  static void Function() bell(RoomKeys keys, void Function() onKnock, {List<Broker>? brokers}) {
    void hear(String _, Uint8List data) => data.length == 1 ? onKnock() : null;
    final topic = '${_base(keys)}/up/+', all = brokers ?? Broker.all;
    for (final b in all) {
      unawaited(b.listen(topic, hear));
    }
    return () {
      for (final b in all) {
        b.drop(topic, hear);
      }
    };
  }

  /// True when at least one broker has the door.
  Future<bool> open() {
    final first = Completer<bool>();
    var left = _all.length;
    for (final b in _all) {
      void hear(String topic, Uint8List data) => _hear(b, topic.split('/').last, data);
      _ears[b] = hear;
      b.listen('$_top/up/+', hear).then((ok) {
        left--;
        if (!first.isCompleted && (ok || left == 0)) first.complete(ok);
      });
    }
    return first.future;
  }

  void _hear(Broker b, String sid, Uint8List data) {
    final have = _links[(b, sid)];
    if (have != null) return have.take(data);
    if (_shut || data.isEmpty || !_sid.hasMatch(sid)) return;
    final back = '$_top/down/$sid';
    if (data.length == 1) {
      b.send(back, const [1]);
      return;
    }
    if (_links.length >= 24) return;
    final link = _links[(b, sid)] = BrokerLink(b, back, () => _gone(b, sid));
    onLink(link..take(data));
  }

  bool _shut = false;

  /// No new guests. Those inside stay connected.
  void close() {
    _shut = true;
    _all.forEach(_rest);
  }

  void _gone(Broker b, String sid) {
    _links.remove((b, sid));
    if (_shut) _rest(b);
  }

  void _rest(Broker b) {
    if (_links.keys.any((k) => k.$1 == b)) return;
    if (_ears.remove(b) case final hear?) b.drop('$_top/up/+', hear);
  }
}
