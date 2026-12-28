import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'code.dart';
import 'link.dart';

/// Two phones on different networks need one introduction before they can talk
/// directly. These public ntfy servers carry that single sealed note each way.
/// They never see the code, the keys, the players or anything said in the room.
const relays = ['ntfy.sh', 'ntfy.envs.net', 'ntfy.adminforge.de', 'ntfy.hostux.net'];

class Relay {
  Relay(this.keys);
  final RoomKeys keys;
  final HttpClient _http = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  final List<WebSocket> _sockets = [];
  bool _closed = false;

  /// Listens on every relay at once and drops duplicates. Completes when the
  /// first relay is listening, or with false when none can be reached.
  Future<bool> listen(String channel, void Function(Map<String, dynamic>) onNote) {
    final up = Completer<bool>();
    final seen = <String>{};
    var down = 0;
    final about = '${keys.topic}-$channel';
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
            if (j['event'] != 'message' || body is! String || !seen.add(body)) continue;
            if (seen.length > 500) seen.remove(seen.first);
            final note = await _open(body, about);
            if (note != null && !_closed) onNote(note);
          }
          _sockets.remove(ws);
        } on Exception {
          if (first && ++down == relays.length && !up.isCompleted) up.complete(false);
        }
        first = false;
        await Future<void>.delayed(Duration(seconds: wait));
        wait = (wait * 2).clamp(1, 30);
      }
    }

    relays.forEach(hold);
    return up.future;
  }

  Future<Map<String, dynamic>?> _open(String body, String about) async {
    try {
      final plain = await openOnce(base64Url.decode(body), keys.psk, about);
      if (plain == null) return null;
      final note = jsonDecode(utf8.decode(gzip.decode(plain)));
      if (note is! Map<String, dynamic>) return null;
      final at = note['at'];
      // Old notes are useless and could be replays.
      if (at is! int || (DateTime.now().millisecondsSinceEpoch - at).abs() > 120000) return null;
      return note;
    } on Exception {
      return null;
    }
  }

  Future<bool> post(String channel, Map<String, dynamic> note) async {
    final about = '${keys.topic}-$channel';
    final plain = gzip.encode(utf8.encode(jsonEncode({...note, 'at': DateTime.now().millisecondsSinceEpoch})));
    final body = utf8.encode(base64Url.encode(await sealOnce(Uint8List.fromList(plain), keys.psk, about)));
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
    return sent.contains(true);
  }

  void close() {
    _closed = true;
    for (final s in _sockets) {
      s.close();
    }
    _http.close(force: true);
  }
}
