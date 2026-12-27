import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

const _repo = 'KumarDeepak16/toli';

/// A newer release on GitHub. Android only installs it when it is signed with
/// the same key as this app, so a swapped file cannot get in.
class Update {
  const Update(this.version, this.url, this.sha256, this.notes);
  final String version, sha256;
  final Uri url;
  final List<String> notes;

  /// Reads GitHub's answer. Null when there is nothing newer for this phone.
  static Update? parse(Object? j, String current, Abi abi) {
    final name = switch (abi) {
      Abi.androidArm64 => 'toli.apk',
      Abi.androidArm => 'toli-32bit.apk',
      _ => null,
    };
    if (j is! Map || j['draft'] == true || j['prerelease'] == true || j['tag_name'] is! String || j['assets'] is! List) return null;
    final version = (j['tag_name'] as String).replaceFirst('v', '');
    if (!newer(version, current)) return null;
    for (final a in (j['assets'] as List).whereType<Map>()) {
      final url = Uri.tryParse('${a['browser_download_url']}'), sha = '${a['digest']}';
      if (a['name'] != name || url == null || !'$url'.startsWith('https://github.com/$_repo/releases/download/')) continue;
      if (!RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(sha)) continue;
      final notes = [
        for (final l in const LineSplitter().convert('${j['body'] ?? ''}'))
          if (l.startsWith('- ')) l.substring(2).trim(),
      ];
      return Update(version, url, sha.substring(7), notes.take(6).toList());
    }
    return null;
  }

  static bool newer(String a, String b) {
    final re = RegExp(r'^(\d{1,4})\.(\d{1,4})\.(\d{1,4})$'), x = re.firstMatch(a), y = re.firstMatch(b);
    if (x == null || y == null) return false;
    for (var i = 1; i <= 3; i++) {
      final d = int.parse(x[i]!) - int.parse(y[i]!);
      if (d != 0) return d > 0;
    }
    return false;
  }

  /// Asks GitHub. Throws when it cannot be reached.
  static Future<Update?> find(String current) async {
    final http = HttpClient()
      ..userAgent = 'toli'
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final q = await http.getUrl(Uri.https('api.github.com', '/repos/$_repo/releases/latest'));
      q.headers.set('accept', 'application/vnd.github+json');
      final r = await q.close().timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) throw HttpException('${r.statusCode}');
      final body = await r.transform(utf8.decoder).join().timeout(const Duration(seconds: 10));
      return parse(jsonDecode(body), current, Abi.current());
    } finally {
      http.close(force: true);
    }
  }

  /// Downloads the APK, or reuses a finished download, and returns the file.
  Future<File> fetch(void Function(double) onProgress) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/update')..createSync(recursive: true);
    final file = File('${dir.path}/toli-$version.apk');
    if (!file.existsSync() || await sha256Of(file) != sha256) await download(url, file, sha256, onProgress);
    return file;
  }

  /// Hands the file to Android, which asks before it installs.
  static Future<bool> install(File f) async => (await OpenFilex.open(f.path, type: 'application/vnd.android.package-archive')).type == ResultType.done;

  /// Old downloads are of no use once the app has moved on.
  static Future<void> tidy() async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/update');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

/// Off the main thread: it takes a second or two on a slow phone.
Future<String> sha256Of(File f) => Isolate.run(() async {
  final sink = Sha256().newHashSink();
  await f.openRead().forEach(sink.add);
  sink.close();
  return [for (final b in (await sink.hash()).bytes) b.toRadixString(16).padLeft(2, '0')].join();
});

/// The file only gets its real name once every byte has been checked.
Future<void> download(Uri url, File to, String sha256, void Function(double) onProgress) async {
  final http = HttpClient()
    ..userAgent = 'toli'
    ..connectionTimeout = const Duration(seconds: 10);
  final part = File('${to.path}.part');
  try {
    final r = await (await http.getUrl(url)).close().timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw HttpException('${r.statusCode}');
    final out = part.openWrite();
    var got = 0;
    try {
      await for (final c in r.timeout(const Duration(seconds: 30))) {
        out.add(c);
        got += c.length;
        if (got > 300 << 20) throw const HttpException('Too large');
        if (r.contentLength > 0) onProgress(got / r.contentLength);
      }
    } finally {
      await out.close();
    }
    if (await sha256Of(part) != sha256) throw const HttpException('The file did not arrive whole');
    part.renameSync(to.path);
  } catch (_) {
    if (part.existsSync()) part.deleteSync();
    rethrow;
  } finally {
    http.close(force: true);
  }
}
