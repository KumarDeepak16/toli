import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'broker.dart';
import 'code.dart';
import 'link.dart';

/// Two phones on different networks need one introduction before they can talk
/// directly. These public ntfy servers, and the brokers, carry that single sealed note each way.
/// They never see the code, the keys, the players or anything said in the room.
const relays = ['ntfy.sh', 'ntfy.envs.net', 'ntfy.adminforge.de', 'ntfy.hostux.net'];

class Relay {
  Relay(this.keys, {this.web = true, List<Broker>? brokers}) : brokers = brokers ?? Broker.all;
  final RoomKeys keys;

  /// Off for notes that only the brokers carry.
  final bool web;
  final List<Broker> brokers;
  final List<void Function()> _drops = [];
  final HttpClient _http = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  final List<WebSocket> _sockets = [];
  bool _closed = false;

  /// Listens on every relay at once and drops duplicates. Completes when the
  /// first relay is listening, or with false when none can be reached.
  Future<bool> listen(String channel, void Function(Map<String, dynamic>) onNote) {
    final up = Completer<bool>();
    final seen = <String>{};
    var down = 0;
    final about = '${keys.topic}-$channel', ways = brokers.length + (web ? relays.length : 0);
    void failed() => ++down == ways && !up.isCompleted ? up.complete(false) : null;

    Future<void> take(String body) async {
      if (!seen.add(body)) return;
      if (seen.length > 500) seen.remove(seen.first);
      final note = await _open(body, about);
      if (note != null && !_closed) onNote(note);
    }

    for (final b in brokers) {
      void hear(String _, Uint8List data) => data.length > 8192 ? null : take(latin1.decode(data));
      _drops.add(() => b.drop('toli/$about', hear));
      b.listen('toli/$about', hear).then((ok) => !ok ? failed() : (up.isCompleted ? null : up.complete(true)));
    }

    Future<void> hold(String server) async {
      var wait = 1, first = true;
      while (!_closed) {
        try {
          final ws = await WebSocket.connect('wss://$server/$about/ws').timeout(const Duration(seconds: 8));
          if (_closed) {
            await ws.close();
            return;
          }
          // Short, so a host that changed networks can be found again soon.
          ws.pingInterval = const Duration(seconds: 10);
          _sockets.add(ws);
          wait = 1;
          await for (final m in ws) {
            if (m is! String || m.length > 8192) continue;
            final j = jsonDecode(m);
            if (j is! Map) continue;
            if (j['event'] == 'open' && !up.isCompleted) up.complete(true);
            final body = j['message'];
            if (j['event'] == 'message' && body is String) await take(body);
          }
          _sockets.remove(ws);
        } on Exception {
          if (first) failed();
        }
        first = false;
        await Future<void>.delayed(Duration(seconds: wait));
        wait = (wait * 2).clamp(1, 30);
      }
    }

    if (web) relays.forEach(hold);
    return up.future;
  }

  Future<Map<String, dynamic>?> _open(String body, String about) async {
    try {
      final plain = await openOnce(base64Url.decode(body), keys.psk, about);
      if (plain == null) return null;
      final note = jsonDecode(utf8.decode(gzip.decode(plain)));
      // No look at the time in it: many phones run minutes early or late. A note played again
      // does no harm, because the handshake that follows is new every time.
      return note is Map<String, dynamic> ? note : null;
    } on Exception {
      return null;
    }
  }

  /// [again] says the same note went out before. The ntfy servers count messages for each address,
  /// and many phones share one, so they are left alone while a broker takes it.
  Future<bool> post(String channel, Map<String, dynamic> note, {bool again = false}) async {
    final about = '${keys.topic}-$channel';
    final plain = gzip.encode(utf8.encode(jsonEncode({...note, 'at': DateTime.now().millisecondsSinceEpoch})));
    final body = utf8.encode(base64Url.encode(await sealOnce(Uint8List.fromList(plain), keys.psk, about)));
    var taken = false;
    for (final b in brokers) {
      if (b.send('toli/$about', body)) taken = true;
    }
    if (!web || taken && again) return taken;
    final sent = await Future.wait(
      relays.map((server) async {
        try {
          final req = await _http.postUrl(Uri.https(server, '/$about'));
          req.headers
            ..set('Cache', 'no')
            ..set('Firebase', 'no');
          req.add(body);
          final res = await req.close().timeout(const Duration(seconds: 8));
          await res.drain<void>();
          return res.statusCode == 200;
        } on Exception {
          return false;
        }
      }),
    );
    return taken || sent.contains(true);
  }

  void close() {
    _closed = true;
    for (final drop in _drops) {
      drop();
    }
    for (final s in _sockets) {
      s.close();
    }
    _http.close(force: true);
  }
}
