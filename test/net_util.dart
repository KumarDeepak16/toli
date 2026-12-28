import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/link.dart';
import 'package:toli/net/room.dart';

const look = [0, 1, 2, 3, 4];
Player person(String name) => Player(randomId(), name, [...look]);
FileHub hub() => FileHub(Directory.systemTemp.createTempSync('toli_test_'));

/// Reaches the host over a real local socket. [sockets] lets a test cut the line.
Dial dialTo(int port, [List<WebSocket>? sockets]) => (RoomKeys k) async {
  try {
    final ws = await WebSocket.connect('ws://127.0.0.1:$port/${k.path}');
    sockets?.add(ws);
    return WsLink(ws);
  } on Exception {
    return null;
  }
};

Future<void> until(bool Function() ok, [String what = 'condition', int seconds = 12]) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('Never happened: $what');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<HostRoom> hostOn(int port, {Duration hold = seatHold}) async {
  final h = HostRoom(person('Host'), hub(), port: port, hold: hold);
  if (!await h.open()) throw StateError('port $port busy');
  return h;
}

Uint8List noise(int n) => Uint8List.fromList(List.generate(n, (i) => (i * 7 + i ~/ 251) & 255));

/// A mono 16 bit WAV of [n] samples, as the phone records it.
Uint8List tone(int n) {
  final d = ByteData(44 + n * 2);
  void tag(int at, String t) => [for (final (i, c) in t.codeUnits.indexed) d.setUint8(at + i, c)];
  tag(0, 'RIFF');
  d.setUint32(4, 36 + n * 2, Endian.little);
  tag(8, 'WAVEfmt ');
  d
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 1, Endian.little)
    ..setUint32(24, 16000, Endian.little)
    ..setUint32(28, 32000, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  tag(36, 'data');
  d.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    d.setInt16(44 + i * 2, (6000 * sin(i / 9) * (.3 + .7 * sin(i / 9000).abs())).round(), Endian.little);
  }
  return d.buffer.asUint8List();
}
