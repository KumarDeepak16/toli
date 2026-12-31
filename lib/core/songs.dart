import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../games/game.dart';
import '../net/code.dart';
import '../net/files.dart';
import '../net/room.dart';
import '../net/tube.dart';
import 'app.dart';

/// A song in the list. Either a file, which travels like any other in the chat, or something
/// from [Tube], whose length is 0 until it plays. The length is in milliseconds.
typedef Track = ({String id, int ms});

/// What the whole room hears at the same moment, and what comes after it.
class Song {
  Song(this.track, {required this.on, required this.at, this.wait = false, this.next = const []}) : _told = DateTime.now();

  static const most = 50, _day = 86400000;

  final Track track;
  final List<Track> next;
  String get id => track.id;
  bool get tube => Tube.has(id);

  /// [wait]: not everyone has the file yet.
  final bool on, wait;

  /// Where it was, in milliseconds, when this phone was told.
  final int at;
  final DateTime _told;

  /// Where it should be now.
  int get now {
    if (!on) return at;
    final n = at + DateTime.now().difference(_told).inMilliseconds;
    return track.ms == 0 ? n : min(n, max(at, track.ms));
  }

  Song but({bool? on, int? at, List<Track>? next}) => Song(track, on: on ?? this.on, at: at ?? now, wait: on == null && wait, next: next ?? this.next);

  Json toJson() => {
    'k': 'song',
    'id': id,
    'ms': track.ms,
    'on': on,
    'at': now,
    'wait': wait,
    'next': [
      for (final t in next) [t.id, t.ms],
    ],
  };

  static Track? _track(Object? id, Object? ms) {
    if (id is! String || ms is! int || ms < 0 || ms > _day) return null;
    return Tube.has(id) || isId(id) && ms > 0 ? (id: id, ms: ms) : null;
  }

  static Song? parse(Json d) {
    final t = _track(d['id'], d['ms']), on = d['on'], at = d['at'], next = d['next'];
    if (t == null || on is! bool || at is! int || at < 0 || at > _day) return null;
    return Song(
      t,
      on: on,
      at: at,
      wait: d['wait'] == true,
      next: [
        if (next is List)
          for (final n in next.take(most))
            if (n case [final id, final ms]) ?_track(id, ms),
      ],
    );
  }
}

/// Plays songs on all phones together. The files go to every phone first and are played from
/// there, so a slow line makes the start later but never lets the music stutter. The songs
/// that come next are on their way while one plays.
class Songs {
  Songs(this.room, {this.patience = const Duration(seconds: 25)}) {
    _sub = room.signals.listen((s) => _on(s.$1, s.$2));
    room.players.addListener(_onPlayers);
    _here = _people();
    // Players drift apart a little over minutes.
    _beat = Timer.periodic(const Duration(seconds: 10), (_) {
      final s = song.value;
      if (!_leads || s == null || !s.on) return;
      if (s.tube) {
        // Over, while this phone could not see it: Toli was behind another app.
        final long = length(s.track);
        if (long > 0 && s.now > long + 2000) return skip();
        // Ads and slow lines hold it up. The others follow what is really heard here.
        if (_heard case (final id, final at, final then) when id == s.id && DateTime.now().difference(then).inSeconds < 3 && (at - s.now).abs() > 1000) {
          song.value = s.but(at: at);
        }
      }
      _share();
      play();
    });
    now = this;
    // A guest first hears what the room plays already, so the shared one lines up behind it.
    if (shared != null) {
      _late = Timer.periodic(const Duration(seconds: 2), (t) {
        if (!room.isHost && room.net.value != Net.live) return;
        t.cancel();
        if (shared case final id?) addTube(id);
        shared = null;
      });
    }
  }

  final Room room;
  late final StreamSubscription<(String, Json)> _sub;
  late final Timer _beat;
  Timer? _patience, _late;

  /// What everyone listens to, if anything.
  final ValueNotifier<Song?> song = ValueNotifier(null);

  /// Songs picked here that are still being made small.
  final ValueNotifier<int> making = ValueNotifier(0);

  /// The songs of the room this phone is in.
  static Songs? now;

  /// Shared to Toli while no room was open. The next room plays it.
  static String? shared;

  /// The player on screen for what comes from YouTube.
  void Function(Song s)? tube;
  (String, int, DateTime)? _heard;
  final Map<String, int> _lengths = {};
  static final Map<String, String> _names = {};
  final Set<String> _asked = {};

  /// Goes up when a name or a length has come in.
  final ValueNotifier<int> news = ValueNotifier(0);

  int length(Track t) => t.ms > 0 ? t.ms : _lengths[t.id] ?? 0;

  static const longest = Duration(minutes: 15);

  /// How long a song waits for phones that do not have it yet.
  final Duration patience;

  /// Who changed it last. That phone tells newcomers, keeps the others together, and starts the next song.
  String? _leader;
  bool get _leads => _leader == room.me.id;
  bool _gone = false;
  Set<String> _here = {};

  /// Who has which file.
  final Map<String, Set<String>> _have = {};

  /// Files the others know this phone has, and files it still waits for.
  final Set<String> _said = {}, _coming = {};

  /// Phones that never answered, such as those with an older Toli. Nobody waits for them twice.
  final Set<String> _deaf = {};

  /// The file the player has open.
  String? _open;

  Set<String> _people() => {
    for (final p in room.players.value)
      if (p.online && !p.isBot && p.id != room.me.id) p.id,
  };

  /// The name of a song without its ending, and who picked it.
  ({String name, Player? by}) about(String id) {
    if (Tube.has(id)) return (name: _names[id] ?? (Tube.isList(id) ? 'A playlist from YouTube' : 'A song from YouTube'), by: null);
    final m = room.chat.items.where((m) => m.file?.id == id).firstOrNull;
    return (name: m?.file!.name.replaceFirst(RegExp(r'\.m4a$'), '') ?? 'A song', by: m == null ? null : room.player(m.from));
  }

  /// Puts a video or a playlist from YouTube in the list.
  void addTube(String id) {
    final s = song.value;
    if (s != null && s.next.length >= Song.most) return;
    _tell(s == null ? _begin((id: id, ms: 0)) : s.but(next: [...s.next, (id: id, ms: 0)]));
  }

  /// The one on screen: where it is, how long, and whether it plays.
  void hears(String id, int at, int ms, {required bool on}) {
    if (on) _heard = (id, at, DateTime.now());
    if (ms > 0 && _lengths[id] != ms) {
      _lengths[id] = ms;
      news.value++;
    }
  }

  /// A tap on the video itself counts for everyone when this phone leads.
  void byHand(bool on, int at) {
    if (_leads) _change((s) => s.but(on: on, at: at));
  }

  /// What is in the playlist whose turn it is. The first starts, the others come next.
  void opened(String list, List<String> ids) {
    final s = song.value;
    if (!_leads || s == null || s.id != list) return;
    final all = <Track>[
      for (final id in ids)
        if (Tube.isVideo(id)) (id: id, ms: 0),
      ...s.next,
    ];
    _tell(all.isEmpty ? null : _begin(all.first, all.skip(1).take(Song.most).toList()));
  }

  /// YouTube starts at once everywhere. A file waits until everyone has it.
  Song _begin(Track t, [List<Track> next = const []]) => Song(t, on: Tube.has(t.id), at: 0, wait: !Tube.has(t.id), next: next);

  Future<void> _ask(Iterable<Track> all) async {
    for (final t in all) {
      if (_gone) return;
      if (!Tube.has(t.id) || _names.containsKey(t.id) || !_asked.add(t.id)) continue;
      final name = await Tube.title(t.id);
      if (name == null) continue;
      _names[t.id] = name;
      if (!_gone) news.value++;
    }
  }

  /// Makes small copies, sends them to everyone and puts them in the list. The first starts when
  /// all have it. Returns what went wrong with the last one that failed, if any.
  Future<String?> add(List<({File file, String name})> picked) async {
    String? why;
    making.value += picked.length;
    for (final p in picked) {
      why = await _add(p.file, p.name) ?? why;
      if (_gone) return null;
      making.value--;
    }
    return why;
  }

  Future<String?> _add(File f, String name) async {
    if ((song.value?.next.length ?? 0) >= Song.most) return 'The list is full';
    final small = File('${Directory.systemTemp.path}/toli_song_${randomId(4)}.m4a');
    try {
      final ms = await Device.call<int>('songshrink', {'from': f.path, 'to': small.path, 'longest': longest.inMilliseconds});
      if (ms == null || ms == 0) return '$name could not be read. Try an MP3';
      if (ms < 0) return 'Songs can be up to ${longest.inMinutes} minutes';
      if (_gone) return null;
      final dot = name.lastIndexOf('.');
      final meta = FileMeta(randomId(), '${dot > 0 ? name.substring(0, dot) : name}.m4a', await small.length(), songMime);
      await room.files.add(small, meta);
      if (_gone) return null;
      room.say('file', meta.toJson());
      final t = (id: meta.id, ms: ms), s = song.value;
      _tell(s == null ? _begin(t) : s.but(next: [...s.next, t]));
      return null;
    } on FileSystemException {
      return '$name could not be read. Try an MP3';
    } finally {
      if (small.existsSync()) small.deleteSync();
    }
  }

  void _go() {
    final s = song.value;
    if (s != null && s.wait && _leads) _tell(s.but(on: true, at: 0));
  }

  void _ready() {
    if (_leads && (song.value?.wait ?? false) && (_have[song.value!.id] ?? const {}).containsAll(_people().difference(_deaf))) _go();
  }

  void toggle() => _change((s) => s.but(on: !s.on));
  void seek(int ms) => _change((s) => s.but(at: ms));
  void remove(String id) => _change((s) => s.but(next: [...s.next.where((t) => t.id != id)]));
  void stop() => _tell(null);

  /// The next song, or the end after the last one.
  void skip() => _change((s) => s.next.isEmpty ? null : _begin(s.next.first, s.next.sublist(1)));

  void _change(Song? Function(Song) to) {
    if (song.value case final s?) _tell(to(s));
  }

  /// The player reached the end.
  void over() {
    if (_leads) skip();
  }

  void _tell(Song? s) {
    _leader = room.me.id;
    room.signal('*', s?.toJson() ?? const {'k': 'song'});
    _take(s);
    if (s?.wait ?? false) {
      // Songs added meanwhile do not make the first one wait longer.
      if (_waits != s!.id) {
        _calm();
        _waits = s.id;
        _patience = Timer(patience, () {
          _deaf.addAll(_people().where((p) => !_have.values.any((h) => h.contains(p))));
          _go();
        });
      }
      _ready();
    } else {
      _calm();
    }
  }

  /// The song [_patience] runs for.
  String? _waits;

  void _calm() {
    _patience?.cancel();
    _waits = null;
  }

  void _share() => room.signal('*', song.value!.toJson());

  void _on(String from, Json d) {
    switch (d['k']) {
      case 'song':
        _leader = from;
        _calm();
        _take(Song.parse(d));
      case 'songok' when d['id'] is String:
        _deaf.remove(from);
        (_have[d['id'] as String] ??= {}).add(from);
        _ready();
    }
  }

  /// Someone new, or back again, hears it too. Nobody waits for someone who left, and when the
  /// one who leads leaves, the first of the others goes on.
  void _onPlayers() {
    final now = _people(), fresh = now.difference(_here).isNotEmpty;
    _here = now;
    if (song.value == null) return;
    if (!_leads && !now.contains(_leader) && now.every((p) => room.me.id.compareTo(p) < 0)) return _tell(song.value!.but());
    if (fresh && _leads) _share();
    _ready();
  }

  void _take(Song? s) {
    song.value = s;
    play();
    final all = [?s?.track, ...?s?.next];
    for (final t in all) {
      if (!Tube.has(t.id)) _watch(t.id);
    }
    _ask(all);
  }

  /// Tells the others once the file is here.
  void _watch(String id) {
    if (_said.contains(id) || !_coming.add(id)) return;
    final p = room.files.progress(id);
    void look() {
      if (p.value < 1 && !_gone) return;
      p.removeListener(look);
      _coming.remove(id);
      if (_gone) return;
      _said.add(id);
      room.signal('*', {'k': 'songok', 'id': id});
      if (song.value?.id == id) play();
    }

    p.addListener(look);
    look();
  }

  /// Brings the player of this phone to where the song should be.
  Future<void> play() async {
    final s = song.value;
    if (s != null && s.tube) tube?.call(s);
    if (s == null || s.tube || !room.files.has(s.id)) {
      if (_open == null) return;
      _open = null;
      return Device.call<void>('songend');
    }
    if (_open != s.id) {
      _open = s.id;
      await Device.call<void>('songopen', room.files.file(s.id).path);
    }
    // It may have changed while the file was opened.
    final now = song.value;
    if (_gone || now == null || now.id != _open) return;
    await Device.call<void>('songset', {'on': now.on, 'at': now.now});
  }

  void close() {
    _gone = true;
    _beat.cancel();
    _late?.cancel();
    _patience?.cancel();
    _sub.cancel();
    room.players.removeListener(_onPlayers);
    Device.call<void>('songend');
    if (now == this) now = null;
  }
}
