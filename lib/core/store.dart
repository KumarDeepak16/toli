import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import '../net/code.dart';
import '../net/files.dart';
import '../net/room.dart';
import 'level.dart';

/// Everything the app remembers, on this phone only: one small JSON file,
/// one line-per-message file per room, and shared files.
class Store {
  Store(this.dir, this._j) : files = FileHub(Directory('${dir.path}/files'));

  static Future<Store> open([Directory? at]) async {
    final dir = at ?? await getApplicationSupportDirectory();
    var j = <String, dynamic>{};
    for (final name in ['toli.json', 'toli.json.bak']) {
      try {
        j = jsonDecode(await File('${dir.path}/$name').readAsString()) as Map<String, dynamic>;
        break;
      } catch (_) {
        // First run, or a write was cut short: the backup is tried next.
      }
    }
    return Store(dir, j);
  }

  final Directory dir;
  final FileHub files;
  final Map<String, dynamic> _j;
  Future<void> _writing = Future.value();

  void _save() {
    final text = jsonEncode(_j);
    _writing = _writing
        .then((_) async {
          final f = File('${dir.path}/toli.json'), tmp = File('${dir.path}/toli.json.tmp');
          await tmp.writeAsString(text, flush: true);
          if (await f.exists()) await f.rename('${f.path}.bak');
          await tmp.rename(f.path);
        })
        .catchError((_) {});
  }

  /// Waits until everything is on disk.
  Future<void> flush() => _writing;

  Player? get profile {
    final p = Player.parse(_j['me']);
    if (p == null || !isId(p.id)) return null;
    return p
      ..played = _count('played')
      ..won = _count('won')
      ..score = _count('score');
  }

  int _count(String k) => _j[k] is int ? _j[k] as int : 0;
  int get score => _count('score');

  void saveProfile(String name, List<int> look) {
    _j['me'] = Player(profile?.id ?? randomId(), name, look).toJson();
    _save();
  }

  bool flag(String key, {bool or = true}) => _j[key] is bool ? _j[key] as bool : or;
  void setFlag(String key, bool v) {
    _j[key] = v;
    _save();
  }

  /// What [Usage] keeps: a random id, the days not sent yet, messages already shown.
  Map<String, dynamic> get usage => {...?(_j['usage'] as Map?)};
  set usage(Map<String, dynamic> u) {
    _j['usage'] = u;
    _save();
  }

  /// The last room joined, so a closed app can walk back in.
  ({String code, String token, DateTime at})? get lastRoom {
    if (_j['room'] case {'code': final String c, 'token': final String t, 'at': final int at}) {
      return (code: c, token: t, at: DateTime.fromMillisecondsSinceEpoch(at));
    }
    return null;
  }

  void saveRoom(String? code, String? token) {
    _j['room'] = code == null ? null : {'code': code, 'token': token, 'at': DateTime.now().millisecondsSinceEpoch};
    if (code != null && token != null) {
      final all = {...?(_j['seats'] as Map?)}..remove(code);
      _j['seats'] = {code: token, for (final e in all.entries.take(9)) e.key: e.value};
    }
    _save();
  }

  /// Proof for the seat this phone had in a room, for a guest who opens the invite again while
  /// the host still keeps the seat.
  String? seatIn(String code) => switch ((_j['seats'] as Map?)?[code]) {
    final String t => t,
    _ => null,
  };

  /// Sounds kept on top of the board, newest first.
  List<String> get pins => [
    for (final p in _j['pins'] as List? ?? const [])
      if (p is String) p,
  ];

  void pin(String key) {
    final now = pins;
    _j['pins'] = now.contains(key) ? ([...now]..remove(key)) : [key, ...now].take(12).toList();
    _save();
  }

  // --- sounds recorded on this phone ---

  static const maxSounds = 12;
  List<({String id, String name})> get sounds => [
    for (final s in _j['sounds'] as List? ?? const [])
      if (s case {'id': final String id, 'name': final String name} when isId(id)) (id: id, name: name),
  ];

  File soundFile(String id) => File('${dir.path}/sounds/$id.wav');

  void _saveSounds(Iterable<({String id, String name})> all) {
    _j['sounds'] = [
      for (final s in all) {'id': s.id, 'name': s.name},
    ];
    _save();
  }

  void addSound(String id, String name) => _saveSounds([(id: id, name: name), ...sounds].take(maxSounds));

  void dropSound(String id) {
    _saveSounds(sounds.where((s) => s.id != id));
    final f = soundFile(id);
    if (f.existsSync()) f.deleteSync();
  }

  // --- rooms made on this phone ---

  List<SavedRoom> get rooms => [for (final r in _j['rooms'] as List? ?? const []) ?SavedRoom.parse(r)];

  /// Newest first. Old ones past the limit go, together with their chats.
  void keepRoom(SavedRoom r) {
    // Same chat, new code: still the same room.
    final all = [r, ...rooms.where((x) => x.code != r.code && x.log != r.log)];
    _j['rooms'] = [for (final x in all.take(20)) x.toJson()];
    _save();
    all.skip(20).forEach(_dropLog);
  }

  void dropRoom(SavedRoom r) {
    _j['rooms'] = [for (final x in rooms.where((x) => x.code != r.code)) x.toJson()];
    _save();
    _dropLog(r);
  }

  void _dropLog(SavedRoom r) {
    // Past matches may still show this chat.
    if (history.any((h) => h.log == r.log)) return;
    _writing = _writing
        .then((_) async {
          if (await _log(r.log).exists()) await _log(r.log).delete();
        })
        .catchError((_) {});
  }

  // --- history ---

  List<PastMatch> get history => [for (final h in _j['history'] as List? ?? const []) ?PastMatch.parse(h)];

  /// Saves a match and adds its points. Returns the points earned.
  int addMatch(MatchView m, List<Player> players, String log, String me) {
    final won = m.champs.contains(me);
    var streak = 0;
    for (final h in history) {
      if (!h.champs.contains(me)) break;
      streak++;
    }
    final others = players.where((p) => p.id != me);
    final points = Level.points(
      won: won,
      tied: m.champs.isEmpty,
      roundsWon: m.wins[me] ?? 0,
      people: players.length,
      // People count as the middle strength.
      toughest: others.map((p) => p.level ?? 1).fold(0, max),
      streak: won ? streak : 0,
    );
    _j['score'] = _count('score') + points;
    _j['played'] = _count('played') + 1;
    if (won) _j['won'] = _count('won') + 1;
    final list = [...?(_j['history'] as List?)];
    list.insert(0, {
      'kind': m.kind,
      'at': DateTime.now().millisecondsSinceEpoch,
      'bestOf': m.bestOf,
      'log': log,
      'champs': m.champs,
      'players': [
        for (final p in players) {...p.toJson(), 'wins': m.wins[p.id] ?? 0},
      ],
    });
    _j['history'] = list.take(200).toList();
    _save();
    return points;
  }

  void clearHistory() {
    for (final k in ['history', 'score', 'played', 'won', 'rooms']) {
      _j[k] = null;
    }
    _save();
    _writing = _writing
        .then((_) async {
          for (final d in ['chats', 'files']) {
            final x = Directory('${dir.path}/$d');
            if (await x.exists()) await x.delete(recursive: true);
          }
        })
        .catchError((_) {});
  }

  // --- chat logs: append only, so a long chat never gets slower to save ---

  File _log(String id) => File('${dir.path}/chats/$id.jsonl');

  void logChat(String id, ChatMsg m, String name, List<int> look) {
    final line = '${jsonEncode({...m.toJson(), 'name': name, 'look': look})}\n';
    _writing = _writing
        .then((_) async {
          await Directory('${dir.path}/chats').create(recursive: true);
          await _log(id).writeAsString(line, mode: FileMode.append);
        })
        .catchError((_) {});
  }

  bool hasLog(String id) => id.isNotEmpty && _log(id).existsSync();

  Future<List<(ChatMsg, Player)>> readLog(String id) async {
    final out = <(ChatMsg, Player)>[];
    final seen = <String>{};
    for (final line in await _log(id).readAsLines()) {
      try {
        final j = jsonDecode(line) as Map<String, dynamic>;
        final m = ChatMsg.parse(j), p = Player.parse({'id': j['from'], 'name': j['name'], 'look': j['look']});
        if (m != null && p != null && seen.add(m.id)) out.add((m, p));
      } on FormatException {
        // A half-written last line after a crash is skipped.
      }
    }
    return out;
  }
}

/// A room this phone made. Opening it again brings back its code and its chat.
class SavedRoom {
  const SavedRoom(this.code, this.log, this.at, this.people, this.last);
  final String code, log, last;
  final DateTime at;
  final List<Player> people;

  Map<String, dynamic> toJson() => {
    'code': code,
    'log': log,
    'at': at.millisecondsSinceEpoch,
    'people': [for (final p in people) p.toJson()],
    'last': last,
  };

  static SavedRoom? parse(Object? j) {
    if (j case {'code': final String c, 'log': final String l, 'at': final int at, 'people': final List ps, 'last': final String last}) {
      return SavedRoom(c, l, DateTime.fromMillisecondsSinceEpoch(at), [for (final p in ps) ?Player.parse(p)], last);
    }
    return null;
  }
}

class PastMatch {
  PastMatch(this.kind, this.at, this.bestOf, this.log, this.champs, this.players, this.wins);
  final String kind, log;
  final DateTime at;
  final int bestOf;
  final List<String> champs;
  final List<Player> players;
  final List<int> wins;

  static PastMatch? parse(Object? j) {
    if (j case {'kind': final String k, 'at': final int at, 'bestOf': final int b, 'players': final List ps, 'champs': final List c}) {
      final players = [for (final p in ps) ?Player.parse(p)];
      if (players.length != ps.length) return null;
      return PastMatch(k, DateTime.fromMillisecondsSinceEpoch(at), b, '${j['log'] ?? ''}', c.cast(), players, [
        for (final p in ps) (p as Map)['wins'] as int? ?? 0,
      ]);
    }
    return null;
  }
}
