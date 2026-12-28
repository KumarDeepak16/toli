import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Hands the web games in assets/arcade to the WebView, from inside this phone and with no
/// internet. They need a real address: from a file, WebGL may not read its own pictures.
class ArcadeServer {
  ArcadeServer._(this._http, this._key);
  final HttpServer _http;

  /// Other apps can reach this port too, but not guess the way in.
  final String _key;

  static Future<ArcadeServer>? _one;
  static Future<ArcadeServer> get shared => _one ??= _start();

  static const _types = {
    'html': 'text/html; charset=utf-8',
    'js': 'text/javascript; charset=utf-8',
    'css': 'text/css; charset=utf-8',
    'png': 'image/png',
    'webp': 'image/webp',
    'jpg': 'image/jpeg',
    'ttf': 'font/ttf',
    'mp3': 'audio/mpeg',
    'ogg': 'audio/ogg',
  };

  static Future<ArcadeServer> _start() async {
    final r = Random.secure();
    final s = ArcadeServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), [for (var i = 0; i < 16; i++) r.nextInt(16).toRadixString(16)].join());
    s._http.listen(s._answer, onError: (_) {});
    return s;
  }

  Uri page(String kind, {required int seed, required bool sound, required double top, required double bottom, String more = ''}) => Uri.parse(
    'http://127.0.0.1:${_http.port}/$_key/arcade/$kind/index.html#seed=$seed&snd=${sound ? 1 : 0}&top=${top.round()}&bottom=${bottom.round()}$more',
  );

  Future<void> _answer(HttpRequest q) async {
    final res = q.response, path = q.uri.path;
    try {
      final name = path.startsWith('/$_key/') ? path.substring(_key.length + 2) : '';
      if ((name.startsWith('arcade/') || name.startsWith('fonts/')) && !name.contains('..')) {
        final d = await rootBundle.load('assets/$name');
        res.headers
          ..set('Cache-Control', 'max-age=86400')
          ..set('Content-Type', _types[name.split('.').last] ?? 'application/octet-stream');
        res.add(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      } else {
        res.statusCode = HttpStatus.notFound;
      }
    } on FlutterError {
      res.statusCode = HttpStatus.notFound;
    } finally {
      await res.close();
    }
  }
}
