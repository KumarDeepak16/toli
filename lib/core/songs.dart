import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../games/game.dart';
import '../net/code.dart';
import '../net/files.dart';
import '../net/room.dart';
import 'app.dart';

/// A song the whole room hears at the same moment.
class Song {
  Song(this.id, {required this.on, required this.at, this.wait = false}) : _told = DateTime.now();

  /// The file, which travels like any other in the chat.
  final String id;

  /// [wait]: not everyone has the file yet.
  final bool on, wait;

  /// Where it was, in milliseconds, when this phone was told.
  final int at;
  final DateTime _told;

  /// Where it should be now.
  int get now => on ? at + DateTime.now().difference(_told).inMilliseconds : at;

  Json toJson() => {'k': 'song', 'id': id, 'on': on, 'at': now, 'wait': wait};

  static Song? parse(Json d) => switch (d) {
    {'id': final String id, 'on': final bool on, 'at': final int at} when isId(id) && at >= 0 && at < 86400000 => Song(
      id,
      on: on,
      at: at,
      wait: d['wait'] == true,
    ),
    _ => null,
  };
}

/// Plays one song on all phones together. The file goes to every phone first and is played from
/// there, so a slow line makes the start later but never lets the music stutter.
class Songs {
  Songs(this.room) {
    _sub = room.signals.listen((s) => _on(s.$1, s.$2));
    room.players.addListener(_onPlayers);
    _here = _people();
    // Players drift apart a little over minutes.
    _beat = Timer.periodic(const Duration(seconds: 10), (_) => _leads && (song.value?.on ?? false) ? _share() : null);
    now = this;
  }

  final Room room;
  late final StreamSubscription<(String, Json)> _sub;
  late final Timer _beat;
  Timer? _patience;

  /// What everyone listens to, if anything.
  final ValueNotifier<Song?> song = ValueNotifier(null);

  /// The songs of the room this phone is in.
  static Songs? now;

  static const longest = Duration(minutes: 15), patience = Duration(seconds: 25);

  /// The one who changed it last tells newcomers, and keeps the others together.
  bool _leads = false, _gone = false;
  Set<String> _here = {};

  /// Who has the file.
  final Set<String> _have = {};

  /// The file the player has open, and the one waited for.
  String? _open, _coming;

  Set<String> _people() => {
    for (final p in room.players.value)
      if (p.online && !p.isBot && p.id != room.me.id) p.id,
  };

  FileMeta? get meta => song.value == null ? null : room.chat.items.map((m) => m.file).nonNulls.where((f) => f.id == song.value!.id).firstOrNull;

  /// Makes a small copy of [f], sends it to everyone, and starts when all have it.
  /// Returns what went wrong, if anything.
  Future<String?> start(File f, String name) async {
    final small = File('${Directory.systemTemp.path}/toli_song_${randomId(4)}.m4a');
    try {
      final ms = await Device.call<int>('songshrink', {'from': f.path, 'to': small.path, 'longest': longest.inMilliseconds});
      if (ms == null) return 'That song could not be read. Try an MP3';
      if (ms < 0) return 'Songs can be up to ${longest.inMinutes} minutes';
      if (_gone) return null;
      final dot = name.lastIndexOf('.'), title = dot > 0 ? name.substring(0, dot) : name;
      final meta = FileMeta(randomId(), '$title.m4a', await small.length(), 'audio/mp4');
      await room.files.add(small, meta);
      if (_gone) return null;
      _have.clear();
      room.say('file', meta.toJson());
      _tell(Song(meta.id, on: false, at: 0, wait: true));
      _patience?.cancel();
      _patience = Timer(patience, _go);
      _ready();
      return null;
    } on FileSystemException {
      return 'That song could not be read. Try an MP3';
    } finally {
      if (small.existsSync()) small.deleteSync();
    }
  }

  void _go() {
    _patience?.cancel();
    final s = song.value;
    if (s != null && s.wait && _leads) _tell(Song(s.id, on: true, at: 0));
  }

  void _ready() {
    if (_leads && (song.value?.wait ?? false) && _have.containsAll(_people())) _go();
  }

  void toggle() {
    final s = song.value;
    if (s != null) _tell(Song(s.id, on: !s.on, at: s.now));
  }

  void stop() => _tell(null);

  /// The player reached the end.
  void over() {
    if (_leads) stop();
  }

  void _tell(Song? s) {
    _leads = s != null;
    room.signal('*', s?.toJson() ?? const {'k': 'song'});
    song.value = s;
    _play();
  }

  void _share() => room.signal('*', song.value!.toJson());

  void _on(String from, Json d) {
    switch (d['k']) {
      case 'song':
        _leads = false;
        _patience?.cancel();
        song.value = Song.parse(d);
        _play();
      case 'songok' when d['id'] == song.value?.id:
        _have.add(from);
        _ready();
    }
  }

  /// Someone new, or back again, hears it too. Nobody waits for someone who left.
  void _onPlayers() {
    final now = _people(), fresh = now.difference(_here).isNotEmpty;
    _here = now;
    if (fresh && _leads) _share();
    _ready();
  }

  /// Brings the player of this phone to where the song should be.
  Future<void> _play() async {
    final s = song.value;
    if (s == null) {
      _open = null;
      return Device.call<void>('songend');
    }
    if (!room.files.has(s.id)) {
      if (_open != null) await Device.call<void>('songend');
      _open = null;
      return _await(s.id);
    }
    if (_open != s.id) {
      _open = s.id;
      room.signal('*', {'k': 'songok', 'id': s.id});
      await Device.call<void>('songopen', room.files.file(s.id).path);
    }
    // It may have changed while the file was opened.
    final now = song.value;
    if (_gone || now == null || now.id != _open) return;
    await Device.call<void>('songset', {'on': now.on, 'at': now.now});
  }

  void _await(String id) {
    if (_coming == id) return;
    _coming = id;
    final p = room.files.progress(id);
    void look() {
      if (p.value < 1 && !_gone && song.value?.id == id) return;
      p.removeListener(look);
      if (_coming == id) _coming = null;
      if (!_gone && song.value?.id == id) _play();
    }

    p.addListener(look);
  }

  void close() {
    _gone = true;
    _beat.cancel();
    _patience?.cancel();
    _sub.cancel();
    room.players.removeListener(_onPlayers);
    Device.call<void>('songend');
    if (now == this) now = null;
  }
}
