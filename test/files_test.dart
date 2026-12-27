import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/room.dart';

import 'net_util.dart';

Future<FileMeta> put(FileHub hub, int size) async {
  final src = File('${Directory.systemTemp.createTempSync('toli_src_').path}/a.bin')..writeAsBytesSync(noise(size));
  final meta = FileMeta(randomId(), 'holiday.bin', size, 'application/octet-stream');
  await hub.add(src, meta);
  return meta;
}

void main() {
  test('a file from one guest reaches the host and the other guest intact', () async {
    final h = await hostOn(48201);
    final a = GuestRoom(person('A'), hub(), h.code, dials: [dialTo(48201)]);
    final b = GuestRoom(person('B'), hub(), h.code, dials: [dialTo(48201)]);
    await Future.wait([a.join(), b.join()]);
    final sw = Stopwatch()..start();
    final f = await put(a.files, 12 * 1024 * 1024 + 77);
    a.say('file', f.toJson());
    await until(() => b.files.has(f.id), 'file at B', 40);
    // ignore: avoid_print
    print('12 MB across two hops in ${sw.elapsedMilliseconds} ms');
    expect(b.files.file(f.id).readAsBytesSync(), noise(f.size));
    expect(h.files.file(f.id).readAsBytesSync(), noise(f.size));
    await a.leave();
    await b.leave();
    await h.leave();
  });

  test('a cut transfer carries on from where it stopped', () async {
    final h = await hostOn(48202);
    final lines = <WebSocket>[];
    final g = GuestRoom(person('A'), hub(), h.code, dials: [dialTo(48202, lines)]);
    await g.join();
    final f = await put(h.files, 16 * 1024 * 1024);
    final seen = <double>[];
    g.files.progress(f.id).addListener(() => seen.add(g.files.progress(f.id).value));
    h.say('file', f.toJson());
    await until(() => g.files.progress(f.id).value > .15, 'some progress');
    await lines.last.close();
    await until(() => g.files.has(f.id), 'finished after reconnect', 40);
    expect(g.files.file(f.id).readAsBytesSync(), noise(f.size));
    final restart = seen.indexOf(-1);
    expect(restart, greaterThan(0));
    expect(seen[restart + 1], greaterThan(.1), reason: 'did not start over');
    await g.leave();
    await h.leave();
  });
}
