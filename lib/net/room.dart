import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/dart.dart' show DartSha256;
import 'package:flutter/foundation.dart';

import '../games/doodle.dart';
import '../games/game.dart';
import 'code.dart';
import 'files.dart';
import 'lan.dart';
import 'link.dart';

part 'guest.dart';
part 'host.dart';

const maxPlayers = 8;
const protocol = 9;

const _tooBig = 'Too big without a direct line. Try the same Wi-Fi';

/// How long a seat is kept for someone who dropped.
const seatHold = Duration(seconds: 90);

typedef Strokes = List<List<int>>;

/// off: not shared. The rest follow the life of a connection.
enum Net { off, opening, live, joining, reconnecting, lost, closed }

/// Why a guest is out: the room shut, the host said no, or one of the two apps is too old.
enum Out { closed, denied, oldMe, oldHost }

class Player {
  Player(this.id, this.name, this.look, {this.level, this.online = true, this.played = 0, this.won = 0, this.tied = 0, this.score = 0, this.no});
  final String id;
  String name;

  /// [body, colour, eyes, mouth, topper]
  List<int> look;

  /// CPU strength, or null for a person.
  final int? level;
  bool online;

  /// Their record, as their own phone tells it. Just for show.
  int played, won, tied, score;

  /// Their Toli number, to ping them later. See [cleanNumber].
  String? no;
  bool get isBot => level != null;

  Json toJson() => {'id': id, 'name': name, 'look': look, 'level': ?level, 'on': online, 'played': played, 'won': won, 'tied': tied, 'score': score, 'no': ?no};

  static Player? parse(Object? j) {
    if (j is! Map || j['id'] is! String) return null;
    final name = cleanName(j['name']), look = cleanLook(j['look']);
    if (name == null || look == null) return null;
    int count(Object? v) => (intOf(v) ?? 0).clamp(0, 9999999);
    return Player(
      j['id'] as String,
      name,
      look,
      level: intOf(j['level']),
      online: j['on'] != false,
      played: count(j['played']),
      won: count(j['won']),
      tied: count(j['tied']),
      score: count(j['score']),
      no: cleanNumber(j['no']),
    );
  }
}

/// Names travel to other phones, so both sides check them. Always one word:
/// "golu glitch" becomes "GoluGlitch", which fits beside a score.
String? cleanName(Object? v) {
  if (v is! String) return null;
  final s = v
      .replaceAll(RegExp(r'[\x00-\x1f\x7f\u200b-\u200f\u202a-\u202e\u2066-\u2069]'), '')
      .trim()
      .replaceAllMapped(RegExp(r'\s+(\S)'), (m) => m[1]!.toUpperCase());
  return s.isEmpty || s.runes.length > 14 ? null : s;
}

/// Names set aside for their owners, each with the SHA-256 of "name#CODE". Exactly these are
/// closed: with anything added, such as Deepak01, a name is free for everyone. This keeps the
/// names in this app, not in one somebody changed.
const _reserved = {
  'anchal': 'ecbdc4638b9fcbf94717b72ecc4f3227d96bac7d9f8b8ddd99b9f1fa92ef77d1',
  'dumbo': '05a15a359cc99de9f451bf7b2187a3f59692d6ff0f7796fea9c9df1f5044bca3',
  'deepak': '18deed311663954beb35727fad276efe8e35768eaf5dd3d22ea5ecdad87807cd',
  'pixel': '4afac7ed02334181e53afcf934a736874671eb12d5ac4b29eab96499cf48ab34',
  'vivek': 'f7842dd27abcfe8a6dd3d7c4439552d9022c7e306ea5932e825790e016a34440',
  'vivu': '380f141cad5997720cc60e1860f647536c46c984ed415ec9d55bb15b05b05566',
  'radha': '26b3188a76d5e7496dedd6e4dc470f98583c6aa529ebf525338c20006f4d5870',
  'rara': 'b891c8d1ab461590a29f105d073a5944c23a97e53429aaa6488c3420110bd783',
  'robin': '079b5216345b65fbb540458981056cde3ccac8c4aa451cb93a0dc2134cc9e706',
};

bool reserved(String name) => _reserved.containsKey(name.toLowerCase());

/// Whether [code] is the one the owner of a reserved [name] has.
bool opensName(String name, String code) {
  final n = name.toLowerCase();
  return _reserved[n] == hex(const DartSha256().hashSync(utf8.encode('$n#${code.trim().toUpperCase()}')).bytes);
}

/// Five numbers, or thirteen for a person someone put together, see `Parts`.
List<int>? cleanLook(Object? v) {
  if (v is! List || v.length != 5 && v.length != 13 || v.any((x) => x is! int || x < 0 || x > 31)) return null;
  return v.cast<int>();
}

class ChatMsg {
  ChatMsg(this.id, this.from, this.kind, this.body, {this.at = 0, this.seq = 0});
  final String id, from, kind;

  /// text: String. sticker: mood index. doodle: strokes. file: [FileMeta] json.
  final Object body;
  int at;

  /// Order given by the host. 0 while still on its way.
  int seq;
  bool get pending => seq == 0;
  late final FileMeta? file = kind == 'file' ? FileMeta.parse(body) : null;

  Json toJson() => {'id': id, 'from': from, 'k': kind, 'b': body, 'at': at, 'seq': seq};

  static ChatMsg? parse(Object? j, {String? from}) {
    if (j is! Map || !isId(j['id'])) return null;
    final sender = from ?? j['from'];
    if (sender is! String) return null;
    final body = _body(j['k'], j['b']);
    if (body == null) return null;
    return ChatMsg(j['id'] as String, sender, j['k'] as String, body, at: intOf(j['at']) ?? 0, seq: intOf(j['seq']) ?? 0);
  }

  static Object? _body(Object? kind, Object? b) {
    switch (kind) {
      case 'text':
        if (b is! String || b.length > 2000) return null;
        final t = b.trim();
        return t.isEmpty ? null : t;
      case 'sticker':
        return b is int && b >= 0 && b < 32 ? b : null;
      case 'doodle':
        if (b is! List || b.isEmpty || b.length > Doodle.maxStrokes) return null;
        final s = [for (final x in b) ?Doodle.parseStroke(x)];
        final points = s.fold(0, (n, x) => n + x.length);
        return s.length != b.length || points > Doodle.maxPoints ? null : s;
      case 'file':
        return FileMeta.parse(b)?.toJson();
    }
    return null;
  }
}

/// Messages in order, with quick lookup. Notifies once per change.
class ChatLog extends ChangeNotifier {
  final List<ChatMsg> items = [];
  final Map<String, ChatMsg> _byId = {};
  int unread = 0;

  int get lastSeq => items.lastWhere((m) => !m.pending, orElse: () => ChatMsg('', '', '', '')).seq;
  bool has(String id) => _byId.containsKey(id);

  /// Adds a message, or confirms one that was waiting. True when it is new.
  bool put(ChatMsg m, {bool mine = false}) {
    final old = _byId[m.id];
    if (old != null) {
      if (old.pending && !m.pending) {
        old
          ..seq = m.seq
          ..at = m.at;
        items.remove(old);
        _insert(old);
        notifyListeners();
      }
      return false;
    }
    _byId[m.id] = m;
    _insert(m);
    if (!mine) unread++;
    notifyListeners();
    return true;
  }

  void _insert(ChatMsg m) {
    var i = items.length;
    if (!m.pending) {
      while (i > 0 && (items[i - 1].pending || items[i - 1].seq > m.seq)) {
        i--;
      }
    }
    items.insert(i, m);
  }

  void read() {
    if (unread == 0) return;
    unread = 0;
    notifyListeners();
  }
}

/// A match as this player may see it.
class MatchView {
  MatchView(this.j) : endsAt = j['left'] is int ? DateTime.now().add(Duration(milliseconds: j['left'] as int)) : null;
  final Json j;
  final DateTime? endsAt;

  String get id => j['id'] as String;
  String get kind => j['kind'] as String;
  int get bestOf => j['bestOf'] as int;
  int get round => j['round'] as int;
  Json get opts => (j['opts'] as Map).cast();
  Phase get phase => Phase.values[j['phase'] as int];
  List<String> get seats => (j['seats'] as List).cast();
  List<String> get all => (j['all'] as List).cast();
  Map<String, int> get wins => (j['wins'] as Map).cast();
  List<String>? get winners => (j['winners'] as List?)?.cast();
  List<String> get last => (j['last'] as List? ?? const []).cast();
  List<String> get champs => (j['champs'] as List).cast();
  Duration get span => Duration(milliseconds: j['span'] as int);
  Json? get g => (j['g'] as Map?)?.cast();
  String artKey(String pid) => '$id/$round/$pid';
}

/// Something worth a toast or a sound.
class Notice {
  const Notice(this.kind, this.text);

  /// error, info, join, leave, chat
  final String kind, text;
}

/// What the UI talks to. [HostRoom] is the server, [GuestRoom] a visitor.
abstract class Room {
  Room(this.me, this.files);

  /// Opened for people from Online: a code of its own, and nothing is kept.
  bool passing = false;

  /// This phone's own player.
  final Player me;
  final FileHub files;

  /// Changes when the host makes a new code.
  final ValueNotifier<String> codes = ValueNotifier('');
  String get code => codes.value;
  set code(String c) => codes.value = c;

  /// Name of the saved chat on this phone.
  String log = '';

  /// Opened just to talk: everyone lands in the chat, not the lobby.
  bool chatFirst = false;

  final ValueNotifier<List<Player>> players = ValueNotifier(const []);
  final ValueNotifier<MatchView?> match = ValueNotifier(null);
  final ValueNotifier<Net> net = ValueNotifier(Net.off);
  final ChatLog chat = ChatLog();

  /// Drawings by "match/round/player".
  final Map<String, Strokes> art = {};
  final _notices = StreamController<Notice>.broadcast();
  Stream<Notice> get notices => _notices.stream;

  final _signals = StreamController<(String, Json)>.broadcast();

  /// Small private notes between phones in the room, used to set up live voice.
  Stream<(String, Json)> get signals => _signals.stream;

  /// Sends a note to one player, or to everyone with '*'.
  void signal(String to, Json d);

  void _hear(String from, Object? d) {
    if (d is Json && !_signals.isClosed) _signals.add((from, d));
  }

  /// Runs once for every finished match, for history.
  void Function(MatchView m, List<Player> players)? onMatchEnd;

  /// Runs for every confirmed chat message, for the saved log.
  void Function(ChatMsg m)? onChatSaved;

  bool get isHost;
  Player? player(String id) => players.value.where((p) => p.id == id).firstOrNull ?? _gone[id];

  /// People who left, so old messages and scores keep their name.
  final Map<String, Player> _gone = {};

  /// Puts back a saved chat, before the room opens.
  void restore(List<(ChatMsg, Player)> old) {
    for (final (m, p) in old) {
      _gone[p.id] = p;
      chat.put(m, mine: true);
    }
  }

  void act(Json a);
  void say(String kind, Object body);
  Future<void> leave();

  void _notify(String kind, String text) {
    if (!_notices.isClosed) _notices.add(Notice(kind, text));
  }

  void _setPlayers(List<Player> next) {
    for (final p in players.value) {
      if (!next.any((n) => n.id == p.id)) _gone[p.id] = p;
    }
    players.value = next;
  }

  void _setMatch(MatchView? m) {
    final before = match.value;
    if (m != null && m.id != before?.id) art.removeWhere((k, _) => !k.startsWith('${m.id}/'));
    match.value = m;
    if (m != null && m.phase == Phase.matchEnd && !(before?.id == m.id && before!.phase == Phase.matchEnd)) {
      onMatchEnd?.call(m, [for (final id in m.all) ?player(id)]);
    }
  }

  void _dispose() {
    _notices.close();
    _signals.close();
  }
}
