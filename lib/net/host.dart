part of 'room.dart';

/// Opens and closes the ways in. Replaced in tests.
typedef OpenDoor = Future<bool> Function(RoomKeys keys, void Function(Link) onLink);

class _Peer {
  _Peer(this.link);
  final SecureLink link;
  Player? player;
  final Set<String> art = {};
  int tokens = 10;
  DateTime refill = DateTime.now();

  /// Allows a short burst, then [perSecond] messages a second.
  bool allow(int perSecond) {
    final now = DateTime.now();
    final add = now.difference(refill).inMilliseconds * perSecond ~/ 1000;
    if (add > 0) {
      tokens = min(perSecond * 2, tokens + add);
      refill = now;
    }
    if (tokens <= 0) return false;
    tokens--;
    return true;
  }
}

/// The server. Runs inside the host's app and is the only place where moves
/// are judged. Works the same with nobody connected, for solo play.
class HostRoom extends Room {
  HostRoom(super.me, super.files, {this.door, this.stopDoor, this.port = lanPort, this.hold = seatHold}) {
    players.value = [me];
    files.onDone = _fileReady;
  }

  final OpenDoor? door;
  final void Function()? stopDoor;
  final int port;
  final Duration hold;

  LanServer? _lan;
  RoomKeys? _keys;
  final List<_Peer> _peers = [];
  final Map<String, String> _tokens = {};
  final Map<String, Timer> _holds = {};
  final Set<String> _banned = {};
  Match? _match;
  Timer? _clock;
  int _seq = 0;
  bool lanUp = false, webUp = false;

  @override
  bool get isHost => true;
  int get _now => DateTime.now().millisecondsSinceEpoch;

  /// Turns the server on. False when neither Wi-Fi nor internet can be used.
  Future<bool> open() async {
    if (net.value == Net.live || net.value == Net.opening) return true;
    net.value = Net.opening;
    // A saved room keeps its code, so old invites and friends find it again.
    if (code.isEmpty) code = newCode();
    final keys = _keys = await RoomKeys.derive(code);
    try {
      _lan = await LanServer.start(keys, _onLink, port: port);
      lanUp = true;
    } on SocketException {
      lanUp = false;
    }
    // Do not hold up the room while the internet side is still knocking.
    final web = door?.call(keys, _onLink).then((ok) => webUp = ok);
    if (!lanUp) await web;
    if (net.value != Net.opening) return false;
    final ok = lanUp || webUp;
    net.value = ok ? Net.live : Net.off;
    return ok;
  }

  /// Swaps the code while the room stays open. Old invites stop working; people inside stay
  /// and get the new code, so they can still come back after a drop.
  Future<bool> renew() async {
    if (net.value != Net.live) return false;
    final next = newCode(), keys = await RoomKeys.derive(next);
    if (net.value != Net.live) return false;
    _keys = keys;
    _lan?.path = keys.path;
    stopDoor?.call();
    unawaited(door?.call(keys, _onLink).then((ok) => webUp = ok));
    _all({'t': 'code', 'code': next});
    code = next;
    return true;
  }

  /// Turns the server off. The host can keep playing with CPUs.
  Future<void> shut(String why) async {
    if (net.value == Net.off) return;
    for (final p in [..._peers]) {
      p.link.send({'t': 'bye', 'why': why});
      unawaited(p.link.drainAndClose());
    }
    for (final t in _holds.values) {
      t.cancel();
    }
    _holds.clear();
    stopDoor?.call();
    final lan = _lan;
    _lan = null;
    lanUp = webUp = false;
    _tokens.clear();
    net.value = Net.off;
    for (final p in [...players.value]) {
      if (p.id != me.id && !p.isBot) _remove(p.id, quiet: true);
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await lan?.stop();
  }

  @override
  Future<void> leave() async {
    _clock?.cancel();
    _match = null;
    await shut('The host closed the room');
    _dispose();
  }

  Future<void> _onLink(Link raw) async {
    final keys = _keys;
    if (keys == null || _peers.length >= maxPlayers * 2) return raw.close();
    final SecureLink link;
    try {
      link = await SecureLink.open(raw, keys.psk, host: true);
    } catch (_) {
      return;
    }
    final peer = _Peer(link);
    _peers.add(peer);
    link
      ..onMessage = ((m) => _onMessage(peer, m))
      ..onChunk = ((c) => files.onChunk(link, c));
    unawaited(link.done.then((_) => _onGone(peer)));
    Timer(const Duration(seconds: 10), () {
      if (peer.player == null) link.close();
    });
  }

  void _onMessage(_Peer peer, Json m) {
    final who = peer.player;
    if (who == null) {
      if (m['t'] == 'hello') _hello(peer, m);
      return;
    }
    switch (m['t']) {
      case 'act':
        final a = m['a'];
        if (a is! Map<String, dynamic> || m['m'] != _match?.id) return;
        final err = peer.allow(a.containsKey('s') ? 40 : 10) ? _apply(who.id, a) : 'Slow down a little';
        if (err != null) peer.link.send({'t': 'err', 'text': err});
      case 'say':
        final msg = ChatMsg.parse(m['m'], from: who.id);
        if (msg == null) return peer.link.send({'t': 'err', 'text': 'That message could not be sent'});
        if (!peer.allow(5)) return peer.link.send({'t': 'err', 'text': 'Slow down a little'});
        if (chat.has(msg.id)) {
          // Sent again after a reconnect: just confirm it.
          return peer.link.send({
            't': 'chat',
            'items': [chat.items.firstWhere((x) => x.id == msg.id).toJson()],
          });
        }
        _accept(msg);
        if (msg.file case final f? when f.size <= autoFetch) files.fetch(peer.link, f);
      case 'get':
        files.serve(peer.link, m);
      case 'sig':
        if (m['to'] is String && peer.allow(40)) _pass(who.id, m['to'] as String, m['d']);
      case 'bye':
        peer.player = null;
        _remove(who.id);
        peer.link.close();
    }
  }

  void _hello(_Peer peer, Json m) {
    void deny(String why) {
      peer.link.send({'t': 'deny', 'why': why, 'v': protocol});
      unawaited(peer.link.drainAndClose());
    }

    final id = m['id'], name = cleanName(m['name']), look = cleanLook(m['look']);
    if (m['v'] != protocol) {
      final older = (intOf(m['v']) ?? 0) < protocol, who = name ?? 'A friend';
      _notify('error', older ? '$who has an older Toli. Ask them to update it to join' : '$who has a newer Toli. Update yours so they can join');
      // Older apps show this line as it is.
      return deny(older ? 'Your Toli is older than the host\'s. Update it in Settings, then join again' : 'The host has an older Toli. Ask them to update it');
    }
    if (!isId(id) || id == me.id || name == null || look == null) return deny('Your profile could not be read');
    if (_banned.contains(id)) return deny('The host removed you from this room');
    final token = _tokens[id];
    if (token != null && token != m['token']) return deny('That player is already in the room');
    var p = players.value.where((x) => x.id == id).firstOrNull;
    if (p == null && players.value.length >= maxPlayers) return deny('This room is full');

    // A reconnect can arrive before the old link is noticed as dead.
    for (final old in _peers.where((x) => x.player?.id == id).toList()) {
      old.player = null;
      old.link.close();
    }
    _holds.remove(id)?.cancel();
    final back = p != null;
    if (p == null) {
      p = Player(id as String, _unique(name), look);
      _setPlayers([...players.value, p]);
    } else {
      p.online = true;
      _setPlayers([...players.value]);
    }
    if (Player.parse({...m, 'id': id}) case final r?) {
      p
        ..played = r.played
        ..won = r.won
        ..tied = r.tied
        ..score = r.score
        ..no = r.no;
    }
    peer.player = p;
    peer.link.send({'t': 'welcome', 'token': _tokens[p.id] ??= randomId(), 'host': me.id, 'code': code, 'chat': chatFirst});
    _sendPlayers();
    final from = intOf(m['seq']) ?? 0;
    final missed = [
      for (final c in chat.items)
        if (c.seq > from) c,
    ];
    _sendChat(peer, missed.length > 300 ? missed.sublist(missed.length - 300) : missed);
    // Someone who dropped while drawing gets their own canvas back.
    if (_match case final m? when m.phase == Phase.play) {
      if (m.game case Doodle(:final art) when art[p.id]?.isNotEmpty ?? false) {
        peer.link.send({'t': 'art', 'k': '${m.id}/${m.round}/${p.id}', 's': art[p.id]});
      }
    }
    _sendMatch(peer);
    _notify('join', back ? '${p.name} is back' : '${p.name} joined');
  }

  String _unique(String name) {
    final taken = {for (final p in players.value) p.name.toLowerCase()};
    if (!taken.contains(name.toLowerCase())) return name;
    final base = String.fromCharCodes(name.runes.take(12));
    var i = 2;
    while (taken.contains('$base$i'.toLowerCase())) {
      i++;
    }
    return '$base$i';
  }

  void _onGone(_Peer peer) {
    _peers.remove(peer);
    files.linkDown(peer.link);
    final p = peer.player;
    if (p == null || net.value != Net.live) return;
    p.online = false;
    _setPlayers([...players.value]);
    _sendPlayers();
    _notify('leave', '${p.name} lost connection. Keeping the seat');
    _holds[p.id] = Timer(hold, () => _remove(p.id));
  }

  void _remove(String id, {bool quiet = false}) {
    final p = players.value.where((x) => x.id == id).firstOrNull;
    if (p == null) return;
    _holds.remove(id)?.cancel();
    // The seat is free, so the same person may walk in again like anyone else.
    _tokens.remove(id);
    _setPlayers([
      for (final x in players.value)
        if (x.id != id) x,
    ]);
    if (!quiet) _notify('leave', '${p.name} left');
    _sendPlayers();
    if (_match case final m?) {
      m.remove(id, _now);
      _push();
    }
  }

  void kick(String id) {
    _banned.add(id);
    for (final peer in _peers.where((x) => x.player?.id == id).toList()) {
      peer.player = null;
      peer.link.send({'t': 'deny', 'why': 'The host removed you from this room'});
      unawaited(peer.link.drainAndClose());
    }
    _remove(id);
  }

  String? addBot(String name, List<int> look, int level) {
    if (players.value.length >= maxPlayers) return 'The room is full';
    _setPlayers([...players.value, Player('cpu-${randomId(4)}', _unique(name), look, level: level)]);
    _sendPlayers();
    return null;
  }

  void _sendPlayers() => _all({
    't': 'room',
    'players': [for (final p in players.value) p.toJson()],
  });

  void _all(Json m) {
    for (final p in _peers) {
      if (p.player != null) p.link.send(m);
    }
  }

  @override
  void signal(String to, Json d) => _pass(me.id, to, d);

  void _pass(String from, String to, Object? d) {
    for (final p in _peers) {
      final id = p.player?.id;
      if (id != null && id != from && (to == '*' || to == id)) p.link.send({'t': 'sig', 'from': from, 'd': d});
    }
    if (from != me.id && (to == '*' || to == me.id)) _hear(from, d);
  }

  // --- chat ---

  @override
  void say(String kind, Object body) {
    final m = ChatMsg.parse({'id': randomId(), 'k': kind, 'b': body}, from: me.id);
    if (m == null) return _notify('error', 'That message could not be sent');
    _accept(m);
  }

  void _accept(ChatMsg m) {
    m
      ..seq = ++_seq
      ..at = _now;
    chat.put(m, mine: m.from == me.id);
    onChatSaved?.call(m);
    for (final p in _peers) {
      if (p.player != null) _sendChat(p, [m]);
    }
    if (m.from != me.id) _notify('chat', m.id);
  }

  void _sendChat(_Peer p, List<ChatMsg> items) {
    if (items.isEmpty) return;
    p.link.send({
      't': 'chat',
      'items': [for (final m in items) m.toJson()],
      'have': [
        for (final m in items)
          if (m.file case final f? when files.has(f.id)) f.id,
      ],
    });
  }

  void _fileReady(FileMeta f) => _all({'t': 'have', 'f': f.id});

  /// Gets a big file that was not fetched on its own, when its sender is here.
  void fetch(ChatMsg m) {
    final peer = _peers.where((p) => p.player?.id == m.from).firstOrNull;
    if (peer == null) return _notify('error', 'The sender is not here right now');
    if (peer.link.relayed && m.file!.size > maxRelayed) return _notify('error', _tooBig);
    files.fetch(peer.link, m.file!);
  }

  // --- games ---

  /// Starts a match. Returns a reason when it cannot.
  String? start(String kind, int bestOf, Json opts, List<String> seats) {
    if (seats.toSet().length != seats.length || seats.any((s) => !players.value.any((p) => p.id == s && p.online))) {
      return 'Someone on the list is not here';
    }
    final err = Match.validate(kind, bestOf, opts, seats.length);
    if (err != null) return err;
    final bots = {
      for (final p in players.value)
        if (seats.contains(p.id)) p.id: ?p.level,
    };
    if (bots.isNotEmpty && !infoOf(kind).cpu) return '${infoOf(kind).name} is for people only';
    chatFirst = false;
    _match = Match(id: randomId(8), kind: kind, bestOf: bestOf, opts: opts, seats: seats, bots: bots)..begin(_now);
    _push();
    return null;
  }

  @override
  void restore(List<(ChatMsg, Player)> old) {
    super.restore(old);
    _seq = chat.lastSeq;
  }

  void rematch() {
    final m = _match;
    if (m == null) return;
    final seats = [
      for (final s in m.all)
        if (players.value.any((p) => p.id == s && p.online)) s,
    ];
    final err = start(m.kind, m.bestOf, m.opts, seats);
    if (err != null) _notify('error', err);
  }

  void endMatch() {
    _match = null;
    _push();
  }

  @override
  void act(Json a) {
    final err = _apply(me.id, a);
    if (err != null) _notify('error', err);
  }

  String? _apply(String id, Json a) {
    final m = _match;
    if (m == null) return 'No game is running';
    final err = m.act(id, a, _now);
    // Strokes change nothing others can see yet, so they are not broadcast.
    if (err == null && m.game.news && !(a.containsKey('s') || a.containsKey('undo') || a.containsKey('clear'))) _push();
    return err;
  }

  void _push() {
    _clock?.cancel();
    final m = _match;
    if (m == null) {
      _setMatch(null);
      return _all({'t': 'match', 'v': null});
    }
    if (m.wakeAt case final at?) {
      _clock = Timer(Duration(milliseconds: max(0, at - _now)), () {
        m.wake(_now);
        if (_match == m) _push();
      });
    }
    final mine = MatchView(jsonDecode(jsonEncode(m.view(me.id, _now))) as Json);
    if (m.phase != Phase.intro) {
      if (m.game case Doodle(:final gallery)) {
        for (final e in gallery.entries) {
          art[mine.artKey(e.key)] = e.value;
        }
      }
    }
    _setMatch(mine);
    _peers.where((p) => p.player != null).forEach(_sendMatch);
  }

  void _sendMatch(_Peer p) {
    final m = _match;
    if (m == null) return;
    final v = m.view(p.player!.id, _now);
    if (m.phase != Phase.intro) {
      if (m.game case Doodle(:final gallery)) {
        for (final e in gallery.entries) {
          final key = '${m.id}/${m.round}/${e.key}';
          if (p.art.add(key)) p.link.send({'t': 'art', 'k': key, 's': e.value});
        }
      }
    }
    p.link.send({'t': 'match', 'v': v});
  }
}
