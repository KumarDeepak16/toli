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
    return Store(dir, j).._migrate();
  }

  /// Brings what an older version saved up to date. Each step only fills in what is missing.
  void _migrate() {
    // Ties have a count of their own since 1.3.1. Before that they were only in the matches.
    _j['tied'] ??= history.where((m) => _tie(m.champs, m.players.length)).length;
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
      ..tied = _count('tied')
      ..score = _count('score')
      ..no = number;
  }

  /// The number friends can ping. Made once.
  String get number {
    if (cleanNumber(_j['number']) case final n?) return n;
    final n = _j['number'] = newNumber();
    _save();
    return n;
  }

  static const _maxFriends = 40;

  /// Everyone this phone shared a room with, or added by number, newest first.
  List<Player> get friends => [for (final f in _j['friends'] as List? ?? const []) ?Player.parse(f)];

  void _keepFriends(Iterable<Player> all) {
    _j['friends'] = [for (final p in all.take(_maxFriends)) p.toJson()];
    _save();
  }

  /// Only people with a number, because only they can be called.
  void meet(Iterable<Player> people) {
    final now = [
      for (final p in people)
        if (p.no != null) p,
    ];
    if (now.isEmpty) return;
    _keepFriends([...now, ...friends.where((f) => !now.any((p) => p.id == f.id || p.no == f.no))]);
  }

  void unfriend(String id) => _keepFriends(friends.where((f) => f.id != id));

  /// Tags of friends whose phone has not heard yet that this one added them.
  List<String> get owed {
    final all = {for (final f in friends) f.no};
    return [
      for (final n in _j['owed'] as List? ?? const [])
        if (n is String && all.contains(n)) n,
    ];
  }

  void owe(String no, {bool done = false}) {
    _j['owed'] = [...owed.where((n) => n != no), if (!done) no];
    _save();
  }

  int? best(String key) => switch ((_j['best'] as Map?)?[key]) {
    final int n => n,
    _ => null,
  };

  /// Keeps [n] when it is better than what was there. True when it was.
  bool beat(String key, int n, {bool less = false}) {
    final old = best(key);
    if (old != null && (less ? n >= old : n <= old)) return false;
    _j['best'] = {...?(_j['best'] as Map?), key: n};
    _save();
    return true;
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

  /// Who this phone is under Online: random, and new after twelve hours. The same after a restart,
  /// or others would see it twice for a while.
  ({String no, String id}) get guise {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_j['guise'] case {'no': final String no, 'id': final String id, 'at': final int at}
        when cleanNumber(no) != null && isId(id) && (now - at).abs() < const Duration(hours: 12).inMilliseconds) {
      return (no: no, id: id);
    }
    final g = (no: newNumber(), id: randomId());
    _j['guise'] = {'no': g.no, 'id': g.id, 'at': now};
    _save();
    return g;
  }

  /// Sounds sent from this phone, newest first.
  List<String> get recent => [
    for (final p in _j['recent'] as List? ?? const [])
      if (p is String) p,
  ];

  void use(String key) {
    _j['recent'] = [key, ...recent.where((k) => k != key)].take(24).toList();
    _save();
  }

  static const maxLooks = 12;

  /// Players put together on this phone, oldest first.
  List<List<int>> get looks => [
    for (final l in _j['looks'] as List? ?? const [])
      if (cleanLook(l) case final look? when look.length > 5) look,
  ];
  set looks(List<List<int>> all) {
    _j['looks'] = all;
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

  /// One phone, one room. Any other goes, together with its chat.
  void keepRoom(SavedRoom r) {
    // Same chat, new code: still the same room.
    final all = [r, ...rooms.where((x) => x.code != r.code && x.log != r.log)];
    _j['rooms'] = [for (final x in all.take(1)) x.toJson()];
    _save();
    all.skip(1).forEach(_dropLog);
  }

  /// Clears what older versions left behind, when a phone could have many rooms.
  void oneRoom() {
    if (rooms case [final first, _, ...]) keepRoom(first);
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

  static bool _tie(List<String> champs, int players) => champs.isEmpty && players > 1;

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
    if (_tie(m.champs, players.length)) _j['tied'] = _count('tied') + 1;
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
    for (final k in ['history', 'score', 'played', 'won', 'tied', 'rooms', 'best']) {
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
