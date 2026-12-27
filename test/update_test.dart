import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/update.dart';

void main() {
  const base = 'https://github.com/KumarDeepak16/toli/releases/download/v1.2.0';
  final sha = 'a' * 64;
  Map<String, Object?> release({String tag = 'v1.2.0', String url = '$base/toli.apk', String? digest, bool draft = false}) => {
    'tag_name': tag,
    'draft': draft,
    'body': 'Hello\n- One\n- Two\n',
    'assets': [
      {'name': 'sha256.txt', 'browser_download_url': '$base/sha256.txt', 'digest': 'sha256:$sha'},
      {'name': 'toli.apk', 'browser_download_url': url, 'digest': digest ?? 'sha256:$sha'},
      {'name': 'toli-32bit.apk', 'browser_download_url': '$base/toli-32bit.apk', 'digest': 'sha256:$sha'},
    ],
  };

  test('only a newer, complete release from our own repository counts', () {
    final u = Update.parse(release(), '1.0.9', Abi.androidArm64)!;
    expect([u.version, '${u.url}', u.sha256, ...u.notes], ['1.2.0', '$base/toli.apk', sha, 'One', 'Two']);
    expect('${Update.parse(release(), '1.0.9', Abi.androidArm)!.url}', '$base/toli-32bit.apk');
    for (final (j, current, abi) in [
      (release(), '1.2.0', Abi.androidArm64),
      (release(), '1.10.0', Abi.androidArm64),
      (release(), '1.0.0', Abi.androidX64),
      (release(tag: 'latest'), '1.0.0', Abi.androidArm64),
      (release(draft: true), '1.0.0', Abi.androidArm64),
      (release(url: 'https://github.com.evil.example/toli.apk'), '1.0.0', Abi.androidArm64),
      (release(url: 'http://github.com/KumarDeepak16/toli/releases/download/v1.2.0/toli.apk'), '1.0.0', Abi.androidArm64),
      (release(digest: 'null'), '1.0.0', Abi.androidArm64),
      ([1, 2], '1.0.0', Abi.androidArm64),
      ({'message': 'rate limit'}, '1.0.0', Abi.androidArm64),
    ]) {
      expect(Update.parse(j, current, abi), isNull);
    }
  });

  test('a download is kept only when every byte checks out', () async {
    final data = List.generate(200000, (i) => i % 251);
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((q) async {
      q.response.contentLength = q.uri.path == '/short' ? -1 : data.length;
      q.response.add(q.uri.path == '/short' ? data.sublist(0, 1000) : data);
      await q.response.close();
    });
    final dir = Directory.systemTemp.createTempSync('toli_update_'), f = File('${dir.path}/a.apk');
    final ref = File('${dir.path}/ref')..writeAsBytesSync(data);
    final good = await sha256Of(ref);
    var last = 0.0;
    Uri at(String p) => Uri.parse('http://127.0.0.1:${server.port}$p');
    await expectLater(download(at('/short'), f, good, (_) {}), throwsA(isA<HttpException>()));
    expect([for (final x in dir.listSync()) x.uri.pathSegments.last], ['ref'], reason: 'nothing half-finished stays behind');
    await download(at('/ok'), f, good, (v) => last = v);
    expect((f.readAsBytesSync().length, last), (data.length, 1.0));
    await server.close(force: true);
    dir.deleteSync(recursive: true);
  });
}
