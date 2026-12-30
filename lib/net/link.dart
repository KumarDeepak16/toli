import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

/// An ordered, reliable pipe of binary messages between two phones.
abstract class Link {
  Stream<Uint8List> get incoming;
  void send(Uint8List data);
  Future<void> close();

  /// Through somebody else's server, so big files stay away from it.
  bool get relayed;
}

class WsLink implements Link {
  WsLink(this.socket);
  final WebSocket socket;

  @override
  bool get relayed => false;

  @override
  late final Stream<Uint8List> incoming = socket.where((m) => m is List<int>).map((m) => m is Uint8List ? m : Uint8List.fromList(m as List<int>));

  @override
  void send(Uint8List data) {
    try {
      if (socket.readyState == WebSocket.open) socket.add(data);
    } on StateError {
      // It is closing right now. Whoever reads notices.
    }
  }

  @override
  Future<void> close() async => socket.close().timeout(const Duration(seconds: 2), onTimeout: () {});
}

/// Seals and opens packets on one background isolate, so a big file transfer
/// never costs the UI a frame. Requests are answered strictly in order.
class _Vault {
  _Vault._(this._port, ReceivePort replies) {
    replies.listen((r) => _waiting.removeAt(0).complete(r as Uint8List?));
  }

  static Future<_Vault>? _shared;
  static Future<_Vault> get shared => _shared ??= _spawn();

  final SendPort _port;
  final List<Completer<Uint8List?>> _waiting = [];

  static Future<_Vault> _spawn() async {
    final hello = ReceivePort(), replies = ReceivePort();
    await Isolate.spawn(_run, (hello.sendPort, replies.sendPort));
    return _Vault._(await hello.first as SendPort, replies);
  }

  static Future<void> _run((SendPort, SendPort) ports) async {
    final inbox = ReceivePort();
    ports.$1.send(inbox.sendPort);
    final cipher = DartChacha20.poly1305Aead();
    await for (final (bool seal, Uint8List key, int n, Uint8List data) in inbox.cast<(bool, Uint8List, int, Uint8List)>()) {
      final nonce = Uint8List(12)..buffer.asByteData().setUint64(4, n);
      final k = SecretKeyData(key);
      Uint8List? out;
      try {
        if (seal) {
          final box = await cipher.encrypt(data, secretKey: k, nonce: nonce);
          out = box.concatenation(nonce: false);
        } else if (data.length >= 16) {
          final cut = data.length - 16;
          final box = SecretBox(Uint8List.sublistView(data, 0, cut), nonce: nonce, mac: Mac(Uint8List.sublistView(data, cut)));
          final open = await cipher.decrypt(box, secretKey: k);
          out = open is Uint8List ? open : Uint8List.fromList(open);
        }
      } on SecretBoxAuthenticationError {
        out = null;
      }
      ports.$2.send(out);
    }
  }

  Future<Uint8List?> call(bool seal, Uint8List key, int n, Uint8List data) {
    final c = Completer<Uint8List?>();
    _waiting.add(c);
    _port.send((seal, key, n, data));
    return c.future;
  }
}

/// Seals one stand-alone message with the room key (handshakes, relay notes).
Future<Uint8List> sealOnce(List<int> data, Uint8List psk, String about) async {
  final box = await Xchacha20.poly1305Aead().encrypt(data, secretKey: SecretKeyData(psk), aad: utf8.encode(about));
  return box.concatenation();
}

Future<Uint8List?> openOnce(Uint8List data, Uint8List psk, String about) async {
  if (data.length < 40) return null;
  try {
    final box = SecretBox.fromConcatenation(data, nonceLength: 24, macLength: 16);
    return Uint8List.fromList(await Xchacha20.poly1305Aead().decrypt(box, secretKey: SecretKeyData(psk), aad: utf8.encode(about)));
  } on SecretBoxAuthenticationError {
    return null;
  }
}

Future<Uint8List> _between(SimpleKeyPair mine, List<int> theirs, List<int> maker) async {
  final shared = await X25519().sharedSecretKey(
    keyPair: mine,
    remotePublicKey: SimplePublicKey(theirs, type: KeyPairType.x25519),
  );
  final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(secretKey: shared, nonce: maker, info: utf8.encode('toli for one v1'));
  return Uint8List.fromList(await key.extractBytes());
}

/// The half of a key pair that everyone may see.
Future<String> openHalf(SimpleKeyPair keys) async => base64Url.encode((await keys.extractPublicKey()).bytes);

/// Seals [text] for the one phone that holds the other half of [half]. Whoever else reads along gets nothing.
Future<String> sealFor(String half, String text) async {
  final once = await X25519().newKeyPair(), pub = (await once.extractPublicKey()).bytes;
  final key = await _between(once, base64Url.decode(half), pub);
  return base64Url.encode([...pub, ...await sealOnce(utf8.encode(text), key, 'toli for one v1')]);
}

/// What [sealFor] made for [keys]. Null when it was for someone else, or is broken.
Future<String?> openFor(SimpleKeyPair keys, Object? sealed) async {
  try {
    final all = base64Url.decode(sealed as String), pub = all.sublist(0, 32);
    final plain = await openOnce(Uint8List.fromList(all.sublist(32)), await _between(keys, pub, pub), 'toli for one v1');
    return plain == null ? null : utf8.decode(plain);
  } on Object {
    return null;
  }
}

/// A [Link] after the handshake. Both sides prove they know the room code and
/// mix in fresh X25519 keys, so an old recording stays unreadable even if the
/// code leaks later. Packets carry an implicit counter: replayed, dropped or
/// edited ones fail to open and end the link.
class SecureLink {
  SecureLink._(this._raw, this._vault, this._tx, this._rx);

  static const _json = 0, _chunk = 1, _ping = 2, _more = 3;
  static const _piece = 48 * 1024, _maxJson = 4 * 1024 * 1024;
  static const pingEvery = Duration(seconds: 3), deadAfter = Duration(seconds: 11);

  final Link _raw;
  final _Vault _vault;
  final Uint8List _tx, _rx;
  int _sent = 0, _got = 0;
  DateTime _heard = DateTime.now();
  Timer? _beat;
  final BytesBuilder _partial = BytesBuilder(copy: false);
  final _done = Completer<void>();
  StreamSubscription<Uint8List>? _sub;

  void Function(Map<String, dynamic> message)? onMessage;
  void Function(Uint8List chunk)? onChunk;
  Future<void> get done => _done.future;
  bool get isOpen => !_done.isCompleted;
  bool get relayed => _raw.relayed;

  /// Throws when the other side does not hold the same room code.
  static Future<SecureLink> open(Link raw, Uint8List psk, {required bool host}) async {
    final vault = await _Vault.shared;
    final first = Completer<Uint8List>();
    SecureLink? link;
    final early = <Uint8List>[];
    final sub = raw.incoming.listen(
      (m) {
        if (!first.isCompleted) {
          first.complete(m);
        } else if (link == null) {
          early.add(m);
        } else {
          link._receive(m);
        }
      },
      onError: (_) {},
      onDone: () {
        if (!first.isCompleted) first.completeError(const SocketException('Closed during handshake'));
        link?.close();
      },
    );
    try {
      final x = X25519();
      final mine = await x.newKeyPair();
      final myPub = Uint8List.fromList((await mine.extractPublicKey()).bytes);
      if (!host) raw.send(await sealOnce(myPub, psk, 'toli hello v1'));
      final sealed = await first.future.timeout(const Duration(seconds: 8));
      final about = host ? 'toli hello v1' : 'toli reply v1 ${hex2(myPub)}';
      final theirs = await openOnce(sealed, psk, about);
      if (theirs == null || theirs.length != 32) throw const HandshakeException('Wrong room code');
      if (host) raw.send(await sealOnce(myPub, psk, 'toli reply v1 ${hex2(theirs)}'));
      final shared = await x.sharedSecretKey(
        keyPair: mine,
        remotePublicKey: SimplePublicKey(theirs, type: KeyPairType.x25519),
      );
      final keys = await Hkdf(
        hmac: Hmac.sha256(),
        outputLength: 64,
      ).deriveKey(secretKey: shared, nonce: psk, info: [...utf8.encode('toli link v1'), ...(host ? theirs : myPub), ...(host ? myPub : theirs)]);
      final k = Uint8List.fromList(await keys.extractBytes());
      final guest = k.sublist(0, 32), server = k.sublist(32);
      link = SecureLink._(raw, vault, host ? server : guest, host ? guest : server).._sub = sub;
      link._beat = Timer.periodic(pingEvery, (_) => link!._tick());
      early.forEach(link._receive);
      return link;
    } catch (_) {
      await sub.cancel();
      await raw.close();
      rethrow;
    }
  }

  static String hex2(List<int> b) => base64Url.encode(b);

  void _tick() {
    if (DateTime.now().difference(_heard) > deadAfter) {
      close();
    } else {
      _seal(Uint8List.fromList(const [_ping]));
    }
  }

  void send(Map<String, dynamic> message) {
    final bytes = utf8.encode(jsonEncode(message));
    for (var at = 0; ; at += _piece) {
      final last = at + _piece >= bytes.length;
      _seal(_frame(last ? _json : _more, Uint8List.sublistView(bytes, at, last ? bytes.length : at + _piece)));
      if (last) return;
    }
  }

  void sendChunk(Uint8List chunk) => _seal(_frame(_chunk, chunk));

  static Uint8List _frame(int type, Uint8List body) => Uint8List(body.length + 1)
    ..[0] = type
    ..setRange(1, body.length + 1, body);

  void _seal(Uint8List frame) {
    if (!isOpen) return;
    _vault(true, _tx, _sent++, frame).then((sealed) {
      if (isOpen && sealed != null) _raw.send(sealed);
    });
  }

  void _receive(Uint8List sealed) {
    if (!isOpen) return;
    _vault(false, _rx, _got++, sealed).then((plain) {
      if (!isOpen) return;
      if (plain == null || plain.isEmpty) return close();
      _heard = DateTime.now();
      final body = Uint8List.sublistView(plain, 1);
      switch (plain[0]) {
        case _chunk:
          onChunk?.call(body);
        case _more:
          _partial.add(body);
          if (_partial.length > _maxJson) close();
        case _json:
          _partial.add(body);
          final Object? message;
          try {
            message = jsonDecode(utf8.decode(_partial.takeBytes()));
          } on FormatException {
            return close();
          }
          if (message is Map<String, dynamic>) onMessage?.call(message);
      }
    });
  }

  void close() {
    if (!isOpen) return;
    _done.complete();
    _beat?.cancel();
    _sub?.cancel();
    _raw.close();
  }

  /// Lets queued packets leave before closing, for goodbyes.
  Future<void> drainAndClose() async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
    close();
  }
}

class HandshakeException implements Exception {
  const HandshakeException(this.message);
  final String message;
  @override
  String toString() => message;
}
