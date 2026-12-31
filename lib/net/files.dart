import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'code.dart';
import 'link.dart';

const maxFile = 1024 * 1024 * 1024;

/// Bigger files wait for a tap instead of filling someone's phone.
const autoFetch = 50 * 1024 * 1024;

/// The most that goes through a public broker when two phones have no direct line.
const maxRelayed = 3 * 1024 * 1024;

/// Songs everyone listens to together. They are gone after the next start.
const songMime = 'audio/mp4';

class FileMeta {
  const FileMeta(this.id, this.name, this.size, this.mime, [this.w = 0, this.h = 0]);
  final String id, name, mime;
  final int size, w, h;
  bool get isImage => mime.startsWith('image/') && w > 0 && h > 0;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'size': size, 'mime': mime, if (w > 0) 'w': w, if (h > 0) 'h': h};

  /// Null unless every field from the other phone is sane.
  static FileMeta? parse(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['name'], size = j['size'], mime = j['mime'], w = j['w'] ?? 0, h = j['h'] ?? 0;
    if (!isId(id) || name is! String || size is! int || mime is! String || w is! int || h is! int) return null;
    if (size < 1 || size > maxFile || mime.length > 100 || w < 0 || h < 0 || w > 20000 || h > 20000) return null;
    // The name is only ever shown or used as a label, never as a path we were told to use.
    var clean = name.replaceAll(RegExp(r'[\x00-\x1f\\/:*?"<>|\u202a-\u202e\u2066-\u2069]'), '_').trim();
    if (clean.length > 80) clean = clean.substring(clean.length - 80);
    return FileMeta(id as String, clean.isEmpty || clean.startsWith('.') ? 'file$clean' : clean, size, mime, w, h);
  }
}

class _Pull {
  _Pull(this.link, this.meta);
  final SecureLink link;
  final FileMeta meta;
  RandomAccessFile? out;
  int got = 0, asked = 0, range = 64 * 1024;
  final List<(int end, DateTime at)> open = [];
  Future<void> writing = Future.value();
}

/// Files move by pull: the receiver asks for ranges and only asks for more as
/// they arrive. That gives resume after a drop, and keeps chat and game moves
/// quick, because a range is sized to about a tenth of a second of traffic.
class FileHub {
  FileHub(this.dir);
  final Directory dir;

  static const _chunk = 48 * 1024, _minRange = 32 * 1024, _maxRange = 2 * 1024 * 1024;

  final Map<String, ValueNotifier<double>> _progress = {};
  final Map<SecureLink, List<_Pull>> _pulls = {};
  final Map<SecureLink, Future<void>> _serving = {};

  /// Called when a download is complete and on disk.
  void Function(FileMeta meta)? onDone;

  File file(String id) => File('${dir.path}/$id');
  bool has(String id) => progress(id).value >= 1;

  /// 0..1 while downloading, 1 when on this phone, below 0 when not started.
  ValueNotifier<double> progress(String id) => _progress.putIfAbsent(id, () => ValueNotifier(file(id).existsSync() ? 1 : -1));

  Future<void> add(File source, FileMeta meta) async {
    await dir.create(recursive: true);
    await source.copy(file(meta.id).path);
    progress(meta.id).value = 1;
  }

  void fetch(SecureLink link, FileMeta meta) {
    if (has(meta.id) || link.relayed && meta.size > maxRelayed) return;
    final q = _pulls.putIfAbsent(link, () => []);
    if (_pulls.values.any((l) => l.any((p) => p.meta.id == meta.id && p.link.isOpen))) return;
    q.add(_Pull(link, meta));
    if (q.length == 1) _begin(q.first);
  }

  Future<void> _begin(_Pull p) async {
    try {
      await dir.create(recursive: true);
      final part = File('${file(p.meta.id).path}.part');
      p.got = await part.exists() ? await part.length() : 0;
      if (p.got > p.meta.size) {
        await part.writeAsBytes(const []);
        p.got = 0;
      }
      p.asked = p.got;
      p.out = await part.open(mode: FileMode.append);
      progress(p.meta.id).value = min(.999, p.got / p.meta.size);
      p.got == p.meta.size ? await _finish(p) : _ask(p);
    } on FileSystemException {
      _drop(p);
    }
  }

  void _ask(_Pull p) {
    while (p.open.length < 2 && p.asked < p.meta.size) {
      final n = min(p.range, p.meta.size - p.asked);
      p.link.send({'t': 'get', 'f': p.meta.id, 'o': p.asked, 'n': n});
      p.asked += n;
      p.open.add((p.asked, DateTime.now()));
    }
  }

  /// Chunk layout: 16 byte file id, 8 byte offset, data.
  void onChunk(SecureLink link, Uint8List c) {
    final p = _pulls[link]?.firstOrNull;
    if (p == null || p.out == null || c.length <= 24 || hex(Uint8List.sublistView(c, 0, 16)) != p.meta.id) return;
    final data = Uint8List.sublistView(c, 24);
    if (ByteData.sublistView(c, 16, 24).getUint64(0) != p.got || p.got + data.length > p.asked) return;
    p.got += data.length;
    p.writing = p.writing.then((_) => p.out!.writeFrom(data)).then((_) {}, onError: (_) => _drop(p));
    progress(p.meta.id).value = min(.999, p.got / p.meta.size);
    while (p.open.isNotEmpty && p.got >= p.open.first.$1) {
      final ms = DateTime.now().difference(p.open.removeAt(0).$2).inMilliseconds;
      if (ms < 120 && !p.link.relayed) p.range = min(p.range * 2, _maxRange);
      if (ms > 350) p.range = max(p.range ~/ 2, _minRange);
    }
    if (p.got == p.meta.size) {
      p.writing.then((_) => _finish(p));
    } else {
      _ask(p);
    }
  }

  Future<void> _finish(_Pull p) async {
    final out = p.out;
    if (out == null) return;
    p.out = null;
    try {
      await out.close();
      await File('${file(p.meta.id).path}.part').rename(file(p.meta.id).path);
      progress(p.meta.id).value = 1;
      onDone?.call(p.meta);
    } on FileSystemException {
      progress(p.meta.id).value = -1;
    }
    _next(p);
  }

  void _drop(_Pull p) {
    p.out?.close().ignore();
    p.out = null;
    progress(p.meta.id).value = -1;
    _next(p);
  }

  void _next(_Pull p) {
    final q = _pulls[p.link];
    q?.remove(p);
    if (q != null && q.isNotEmpty && q.first.out == null) _begin(q.first);
  }

  /// Answers a range request, one at a time per link.
  void serve(SecureLink link, Map<String, dynamic> req) {
    final id = req['f'], from = req['o'], n = req['n'];
    if (!isId(id) || from is! int || n is! int || from < 0 || n < 1 || n > _maxRange || !has(id as String)) return;
    _serving[link] = (_serving[link] ?? Future.value()).then((_) async {
      RandomAccessFile? f;
      try {
        f = await file(id).open();
        await f.setPosition(from);
        final idBytes = [for (var i = 0; i < 32; i += 2) int.parse(id.substring(i, i + 2), radix: 16)];
        for (var at = 0; at < n && link.isOpen; at += _chunk) {
          final data = await f.read(min(_chunk, n - at));
          if (data.isEmpty) return;
          final c = Uint8List(24 + data.length)
            ..setRange(0, 16, idBytes)
            ..setRange(24, 24 + data.length, data);
          c.buffer.asByteData().setUint64(16, from + at);
          link.sendChunk(c);
        }
      } on FileSystemException {
        // File was removed meanwhile; the receiver can ask again.
      } finally {
        await f?.close();
      }
    });
  }

  /// Keeps partial files on disk so the next link can resume them.
  void linkDown(SecureLink link) {
    _serving.remove(link);
    for (final p in _pulls.remove(link) ?? const <_Pull>[]) {
      final out = p.out;
      p.out = null;
      if (out != null) p.writing.whenComplete(() => out.close()).ignore();
      if (!has(p.meta.id)) progress(p.meta.id).value = -1;
    }
  }
}
