import 'dart:async';
import 'dart:io';

import 'code.dart';
import 'link.dart';

const lanPort = 47821;

/// The server inside the host's phone. Only answers people who know the path,
/// and the path comes from the room code.
class LanServer {
  LanServer._(this._http, this.path);
  final HttpServer _http;

  /// Changes with the room code. Open connections are not touched.
  String path;

  static Future<LanServer> start(RoomKeys keys, void Function(Link) onLink, {int port = lanPort}) async {
    final http = await HttpServer.bind(InternetAddress.anyIPv4, port);
    final server = LanServer._(http, keys.path);
    http.listen((req) async {
      if (req.uri.path != '/${server.path}' || !WebSocketTransformer.isUpgradeRequest(req)) {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
        return;
      }
      onLink(WsLink(await WebSocketTransformer.upgrade(req, compression: CompressionOptions.compressionOff)));
    }, onError: (_) {});
    return server;
  }

  Future<void> stop() => _http.close(force: true);
}

String? _lastHost;

/// Finds the host on this Wi-Fi or hotspot by knocking on the room port of
/// every nearby address. Works with no internet at all.
Future<Link?> lanDial(RoomKeys keys, {int port = lanPort, List<String> extra = const []}) async {
  final spots = <String>{?_lastHost, ...extra};
  try {
    for (final n in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      // Mobile data is somebody else's network. Never knock there.
      if (RegExp(r'^(rmnet|ccmni|pdp|tun|ppp|v4-)', caseSensitive: false).hasMatch(n.name)) continue;
      for (final a in n.addresses) {
        final b = a.rawAddress;
        final private = b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] < 32) || (b[0] == 192 && b[1] == 168);
        if (!private) continue;
        for (var i = 1; i < 255; i++) {
          if (i != b[3]) spots.add('${b[0]}.${b[1]}.${b[2]}.$i');
        }
      }
    }
  } on SocketException {
    // No network list: only the known spots are tried.
  }
  if (spots.isEmpty) return null;

  final found = Completer<Link?>();
  var left = spots.length;
  Future<void> knock(String ip) async {
    try {
      (await Socket.connect(ip, port, timeout: const Duration(milliseconds: 1200))).destroy();
      if (found.isCompleted) return;
      final ws = await WebSocket.connect('ws://$ip:$port/${keys.path}', compression: CompressionOptions.compressionOff).timeout(const Duration(seconds: 3));
      if (found.isCompleted) {
        await ws.close();
      } else {
        _lastHost = ip;
        found.complete(WsLink(ws));
      }
    } on Exception {
      // Nobody there, or not a Toli room.
    } finally {
      if (--left == 0 && !found.isCompleted) found.complete(null);
    }
  }

  spots.forEach(knock);
  return found.future;
}
