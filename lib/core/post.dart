import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../games/game.dart';
import '../net/code.dart';
import '../net/room.dart';
import 'app.dart';
import 'wav.dart';

/// Sounds on their way between phones. A built-in sound travels as its name. A
/// recording travels as its id: a phone that does not have it yet asks once, keeps
/// it until the next room, and from then on the id is enough.
class SoundPost {
  SoundPost(this.room, {this.onHeard, Directory? keep}) : _keep = keep ?? Directory('${Directory.systemTemp.path}/toli_sounds') {
    try {
      if (_keep.existsSync()) _keep.deleteSync(recursive: true);
    } on FileSystemException {
      // Left for next time.
    }
    _sub = room.signals.listen((s) => _on(s.$1, s.$2));
    now = this;
  }

  final Room room;

  /// Who sent it, and what it is called.
  final void Function(Player from, String name)? onHeard;
  final Directory _keep;
  late final StreamSubscription<(String, Json)> _sub;
  final _heard = <String, DateTime>{};

  /// Recordings asked for, "sender/key", with their name.
  final _asked = <String, String>{};

  /// The longest tape, fifteen seconds, is 480 KB.
  static const maxBytes = 560 * 1024, mine = 'rec-';

  /// The post of the room this phone is in.
  static SoundPost? now;

  /// Tapes made on this phone in this room, and tapes on their way here.
  final _tapes = <String, File>{};
  final _coming = <String, Completer<File?>>{};

  /// Keeps a tape so that others can ask for it. Returns its key.
  String keepTape(List<int> bytes) {
    final key = 'tape-${randomId()}';
    _tapes[key] = _file('me', key)
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    return key;
  }

  /// The tape [key] made by [from]. Null when it does not arrive.
  Future<File?> tape(String from, String key) {
    if (_tapes[key] case final own?) return Future.value(own);
    final file = _file(from, key);
    if (file.existsSync()) return Future.value(file);
    final wait = _coming['$from/$key'] ??= Completer();
    room.signal(from, {'k': 'sndask', 's': key});
    return wait.future.timeout(const Duration(seconds: 20), onTimeout: () => null).whenComplete(() => _coming.remove('$from/$key'));
  }

  void close() {
    _sub.cancel();
    if (now == this) now = null;
  }

  static void send(Room room, String key) {
    final own = store.sounds.where((s) => '$mine${s.id}' == key).firstOrNull;
    own == null ? Sound.send(key) : unawaited(Sound.play1(store.soundFile(own.id).path));
    room.signal('*', {'k': 'snd', 's': key, 'n': ?own?.name});
  }

  void _on(String from, Json d) {
    final p = room.player(from), key = d['s'];
    if (p == null || key is! String || !RegExp(r'^[\w-]{1,40}$').hasMatch(key)) return;
    switch (d['k']) {
      case 'snd':
        // One person cannot drown out the rest.
        final now = DateTime.now();
        if (now.difference(_heard[from] ?? DateTime(0)) < const Duration(seconds: 1)) return;
        _heard[from] = now;
        if (!key.startsWith(mine)) {
          Sound.send(key);
          return onHeard?.call(p, key.split('-').last.replaceAll('_', ' '));
        }
        final name = _clean(d['n']), file = _file(from, key);
        if (file.existsSync()) return _play(p, file, name);
        if (_asked.length > 20) _asked.clear();
        _asked['$from/$key'] = name;
        room.signal(from, {'k': 'sndask', 's': key});
      case 'sndask':
        final own = store.sounds.where((s) => '$mine${s.id}' == key).firstOrNull;
        final f = own == null ? _tapes[key] : store.soundFile(own.id);
        if (f == null) return;
        if (f.existsSync()) room.signal(from, {'k': 'snddata', 's': key, 'b': base64Encode(f.readAsBytesSync())});
      case 'snddata':
        final name = _asked.remove('$from/$key'), wait = _coming['$from/$key'], b = d['b'];
        if ((name == null && wait == null) || b is! String || b.length > maxBytes * 4 / 3 + 4) return;
        final Uint8List bytes;
        try {
          bytes = base64Decode(b);
        } on FormatException {
          return;
        }
        // Only what our own recorder writes.
        if (Wav.parse(bytes) == null) return;
        final f = _file(from, key)
          ..createSync(recursive: true)
          ..writeAsBytesSync(bytes);
        if (wait != null && !wait.isCompleted) wait.complete(f);
        if (name != null) _play(p, f, name);
    }
  }

  // The sender is part of the name, so nobody can replace a friend's sound.
  File _file(String from, String key) => File('${_keep.path}/${from}_$key.wav');

  void _play(Player p, File f, String name) {
    unawaited(Sound.play1(f.path, 4));
    onHeard?.call(p, name);
  }

  static String _clean(Object? n) {
    final t = n is String ? n.trim() : '';
    return t.isEmpty ? 'A sound' : String.fromCharCodes(t.runes.take(16));
  }
}
