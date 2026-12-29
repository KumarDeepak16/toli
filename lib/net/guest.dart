part of 'room.dart';

typedef Dial = Future<Link?> Function(RoomKeys keys);

class GuestRoom extends Room {
  GuestRoom(super.me, super.files, String code, {required this.dials, this.patience = Duration.zero}) {
    this.code = code;
    files.onDone = (_) {};
  }

  /// Ways to reach the host, best first. Later ones start a moment later.
  final List<Dial> dials;

  /// When each of [dials] starts, in milliseconds. The last is the detour through a broker,
  /// which only gets its turn when the direct ways take long.
  static const _starts = [0, 400, 3500];

  /// How long the first join keeps knocking, because the host may be about to open the app.
  final Duration patience;

  /// How long to keep trying before asking the player.
  static const giveUp = Duration(seconds: 90);

  RoomKeys? _keys;
  SecureLink? _link;

  /// Proves this is the same player after a drop. Saved so a closed app can return.
  String? token;
  String hostId = '';
  bool _left = false, _trying = false;

  /// Why the room ended, when it did.
  String ended = '';
  Out out = Out.closed;

  @override
  bool get isHost => false;

  /// First join. False when no way in was found or the host said no.
  Future<bool> join() async {
    net.value = Net.joining;
    _keys = await RoomKeys.derive(code);
    final since = Stopwatch()..start();
    for (var i = 0; (i < 2 || since.elapsed < patience) && !_left && net.value == Net.joining; i++) {
      if (i > 1) await Future<void>.delayed(const Duration(milliseconds: 600));
      if (await _attempt()) return true;
    }
    if (net.value == Net.joining) {
      ended = 'No open room answered. Check that the host has it open, or ask for a new invite';
      net.value = Net.lost;
    }
    return false;
  }

  /// First route to answer wins. The nearby route is quick to fail, so it is
  /// tried again and again while the slower ones are still working.
  Future<Link?> _dial() {
    final out = Completer<Link?>();
    var left = dials.length;
    Future<void> run(int i) async {
      await Future<void>.delayed(Duration(milliseconds: _starts[min(i, 2)]));
      do {
        if (out.isCompleted || _left) break;
        final l = await dials[i](_keys!).catchError((_) => null);
        if (l != null) {
          out.isCompleted || _left ? unawaited(l.close()) : out.complete(l);
          break;
        }
        if (i == 0 && left > 1) await Future<void>.delayed(const Duration(milliseconds: 1200));
      } while (i == 0 && left > 1);
      if (--left == 0 && !out.isCompleted) out.complete(null);
    }

    for (var i = 0; i < dials.length; i++) {
      run(i);
    }
    return out.future;
  }

  Future<bool> _attempt() async {
    final raw = await _dial();
    if (raw == null) return false;
    if (_left) {
      await raw.close();
      return false;
    }
    final SecureLink link;
    try {
      link = await SecureLink.open(raw, _keys!.psk, host: false);
    } catch (_) {
      return false;
    }
    final welcome = Completer<bool>();
    link
      ..onMessage = ((m) {
        if (m['t'] == 'welcome' && !welcome.isCompleted) {
          token = m['token'] as String?;
          hostId = m['host'] as String? ?? '';
          chatFirst = m['chat'] == true;
          welcome.complete(true);
        } else if (m['t'] == 'deny') {
          _deny(m);
          if (!welcome.isCompleted) welcome.complete(false);
          link.close();
        } else {
          _onMessage(link, m);
        }
      })
      ..onChunk = ((c) => files.onChunk(link, c));
    unawaited(
      link.done.then((_) {
        if (!welcome.isCompleted) welcome.complete(false);
        files.linkDown(link);
        if (_link == link) {
          _link = null;
          _retry();
        }
      }),
    );
    link.send({
      't': 'hello',
      'v': protocol,
      'id': me.id,
      'token': token,
      'name': me.name,
      'look': me.look,
      'played': me.played,
      'won': me.won,
      'tied': me.tied,
      'score': me.score,
      'no': me.no,
      'seq': chat.lastSeq,
    });
    final ok = await welcome.future.timeout(const Duration(seconds: 10), onTimeout: () => false);
    if (!ok || _left) {
      link.close();
      return false;
    }
    _link = link;
    net.value = Net.live;
    // Anything typed while offline goes out now. The host drops duplicates.
    for (final m in chat.items.where((m) => m.pending)) {
      link.send({'t': 'say', 'm': m.toJson()});
    }
    _resumeFiles();
    return true;
  }

  Future<void> _retry() async {
    if (_left || _trying || net.value == Net.closed) return;
    _trying = true;
    net.value = Net.reconnecting;
    final since = DateTime.now();
    var wait = 300;
    while (!_left && net.value == Net.reconnecting && DateTime.now().difference(since) < giveUp) {
      await Future<void>.delayed(Duration(milliseconds: wait));
      wait = min(wait * 2, 4000);
      if (_left || net.value != Net.reconnecting) break;
      if (await _attempt()) {
        // The new link may already have dropped again.
        if (_link == null) {
          net.value = Net.reconnecting;
          continue;
        }
        break;
      }
    }
    _trying = false;
    if (!_left && net.value == Net.reconnecting) {
      ended = 'The room went quiet';
      net.value = Net.lost;
    }
  }

  /// The player asked to try again after [Net.lost].
  Future<void> again() async {
    if (_keys == null || token == null) {
      await join();
    } else {
      await _retry();
    }
  }

  void _deny(Json m) {
    final why = m['why'] is String ? m['why'] as String : 'The host said no', v = intOf(m['v']);
    // Up to 1.1.2 a host sends no number with its no, only this line.
    final old = v == null ? why.startsWith('Update Toli') : v < protocol;
    out = old
        ? Out.oldHost
        : (v ?? 0) > protocol
        ? Out.oldMe
        : Out.denied;
    _end(switch (out) {
      Out.oldHost => 'The host has an older version of Toli. Ask them to update it, then join again',
      Out.oldMe => 'This room needs a newer version of Toli than yours. Update it, then join again',
      _ => why,
    });
  }

  Future<void> _renewed(String next) async {
    final keys = await RoomKeys.derive(next);
    if (_left) return;
    _keys = keys;
    code = next;
  }

  void _end(String why) {
    if (net.value == Net.closed) return;
    ended = why;
    net.value = Net.closed;
  }

  void _onMessage(SecureLink link, Json m) {
    switch (m['t']) {
      case 'room':
        final list = m['players'];
        if (list is List) _setPlayers([for (final p in list) ?Player.parse(p)]);
      case 'match':
        final v = m['v'];
        try {
          _setMatch(v is Json ? MatchView(v) : null);
        } on TypeError {
          _notify('error', 'The host sent something this version cannot show');
        }
      case 'art':
        final k = m['k'], s = m['s'];
        if (k is String && s is List && art.length < 200) art[k] = [for (final x in s) ?Doodle.parseStroke(x)];
      case 'chat':
        final items = m['items'], have = m['have'];
        if (items is! List) return;
        for (final j in items) {
          final c = ChatMsg.parse(j);
          if (c == null || c.pending) continue;
          final wasMine = c.from == me.id;
          final fresh = chat.put(c, mine: wasMine);
          if (fresh || wasMine) onChatSaved?.call(c);
          if (fresh && !wasMine) _notify('chat', c.id);
        }
        if (have is List) _ready.addAll(have.whereType<String>());
        _resumeFiles();
      case 'have':
        if (m['f'] case final String f) _ready.add(f);
        _resumeFiles();
      case 'get':
        files.serve(link, m);
      case 'sig':
        if (m['from'] case final String from) _hear(from, m['d']);
      case 'err':
        if (m['text'] case final String t) _notify('error', t);
      case 'code':
        if (parseCode('${m['code']}') case final next?) unawaited(_renewed(next));
      case 'bye':
        out = Out.closed;
        _end(m['why'] is String ? m['why'] as String : 'The host closed the room');
        link.close();
    }
  }

  /// Files the host can hand out.
  final Set<String> _ready = {};

  void _resumeFiles() {
    final link = _link;
    if (link == null) return;
    for (final m in chat.items) {
      final f = m.file;
      if (f != null && m.from != me.id && f.size <= autoFetch && _ready.contains(f.id) && !files.has(f.id)) files.fetch(link, f);
    }
  }

  void fetch(ChatMsg m) {
    final link = _link, f = m.file;
    if (link == null || f == null || !_ready.contains(f.id)) return _notify('error', 'Not ready yet. Try again in a moment');
    if (link.relayed && f.size > maxRelayed) return _notify('error', _tooBig);
    files.fetch(link, f);
  }

  @override
  void signal(String to, Json d) => _link?.send({'t': 'sig', 'to': to, 'd': d});

  @override
  void act(Json a) {
    final link = _link;
    if (link == null) return _notify('error', 'Reconnecting. One moment');
    link.send({'t': 'act', 'm': match.value?.id, 'a': a});
  }

  @override
  void say(String kind, Object body) {
    final m = ChatMsg.parse({'id': randomId(), 'k': kind, 'b': body}, from: me.id);
    if (m == null) return _notify('error', 'That message could not be sent');
    m.at = DateTime.now().millisecondsSinceEpoch;
    chat.put(m, mine: true);
    _link?.send({'t': 'say', 'm': m.toJson()});
  }

  @override
  Future<void> leave() async {
    _left = true;
    final link = _link;
    _link = null;
    link?.send({'t': 'bye'});
    await link?.drainAndClose();
    net.value = Net.closed;
    _dispose();
  }
}
