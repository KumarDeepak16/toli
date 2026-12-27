import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/link.dart';
import 'package:toli/net/room.dart';

const look = [0, 1, 2, 3, 4, 5];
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
