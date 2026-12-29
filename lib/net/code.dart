import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';

/// Where invite links point. The code sits after '#', which browsers never
/// send to the website, so the site cannot see who plays with whom.
const site = 'https://toli.1619.in';

/// No 0/O, 1/I/L or U: easy to read out loud.
const alphabet = '23456789ABCDEFGHJKMNPQRSTVWXYZ';
const codeLength = 8;

String newCode([Random? r]) {
  final rng = r ?? Random.secure();
  return String.fromCharCodes([for (var i = 0; i < codeLength; i++) alphabet.codeUnitAt(rng.nextInt(alphabet.length))]);
}

String prettyCode(String c) => c.length == codeLength ? '${c.substring(0, 4)} ${c.substring(4)}' : c;
String inviteLink(String code) => '$site/#$code';

/// Finds a room code in a link, a typed code, or a whole pasted message.
String? parseCode(String input) {
  final text = input.trim();
  final link = RegExp(r'(?:toli\.1619\.in/?(?:j/?)?#|toli://join/)([0-9A-Za-z]{4}[ -]?[0-9A-Za-z]{4})(?![0-9A-Za-z])', caseSensitive: false).firstMatch(text);
  final raw = (link?[1] ?? text).toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  if (raw.length != codeLength || raw.split('').any((c) => !alphabet.contains(c))) return null;
  return raw;
}

/// Everything derived from the room code. Slow on purpose (Argon2id), so
/// guessing codes from captured traffic is not practical.
class RoomKeys {
  const RoomKeys(this.topic, this.path, this.psk);
  final String topic, path;
  final Uint8List psk;

  static final _known = <String, Future<RoomKeys>>{};

  /// Takes up to a second on a slow phone, so each code is worked out once.
  static Future<RoomKeys> derive(String code) {
    if (_known.length > 40) _known.clear();
    return _known[code] ??= _derive(code);
  }

  static Future<RoomKeys> _derive(String code) => Isolate.run(() async {
    final key = await DartArgon2id(
      memory: 19456,
      iterations: 2,
      parallelism: 1,
      hashLength: 64,
    ).deriveKeyFromPassword(password: code, nonce: 'toli room key v1'.codeUnits);
    final b = Uint8List.fromList(await key.extractBytes());
    return RoomKeys(hex(b.sublist(0, 16)), hex(b.sublist(16, 32)), b.sublist(32));
  });
}

String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

String randomId([int bytes = 16]) {
  final r = Random.secure();
  return hex([for (var i = 0; i < bytes; i++) r.nextInt(256)]);
}

final _id = RegExp(r'^[0-9a-f]{32}$');
bool isId(Object? v) => v is String && _id.hasMatch(v);

/// Every phone has a number of ten digits. Friends who know it can ping the phone while Toli is open.
String newNumber([Random? r]) {
  final rng = r ?? Random.secure();
  return '${1 + rng.nextInt(9)}${[for (var i = 0; i < 9; i++) rng.nextInt(10)].join()}';
}

String? cleanNumber(Object? v) {
  final s = v is String ? v.replaceAll(RegExp(r'[\s-]'), '') : '';
  return RegExp(r'^[1-9]\d{9}$').hasMatch(s) ? s : null;
}

String prettyNumber(String n) => '${n.substring(0, 3)} ${n.substring(3, 6)} ${n.substring(6)}';
