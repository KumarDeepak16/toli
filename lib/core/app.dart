import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../net/bell.dart';
import '../net/broker.dart';
import '../net/lan.dart';
import '../net/lobby.dart';
import '../net/room.dart';
import '../net/rtc.dart';
import 'level.dart';
import 'store.dart';
import 'usage.dart';

/// Kept equal to pubspec.yaml by a test.
const appVersion = '1.8.0';

late Store store;

/// The room this phone is in, if any. One at a time.
final ValueNotifier<Room?> currentRoom = ValueNotifier(null);

/// Android side: sounds, battery, notifications. Silent everywhere else.
abstract final class Device {
  static const _ch = MethodChannel('toli/device');

  static Future<T?> call<T>(String m, [Object? args]) async {
    try {
      return await _ch.invokeMethod<T>(m, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static void listen(Future<void> Function(MethodCall) on) => _ch.setMethodCallHandler(on);
  static void awake(bool on) => call<void>('awake', on);

  /// [picture] is an asset shown beside the text, usually someone's face.
  static void notify(String title, String body, [String? picture]) => call<void>('notify', {'title': title, 'body': body, 'picture': picture});
  static bool get inFront => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.paused || AppLifecycleState.hidden || AppLifecycleState.detached => false,
    _ => true,
  };
}

/// True when motion should be light: a low battery, a weak phone, the system
/// setting, or the player's own choice.
abstract final class Calm {
  static final ValueNotifier<bool> on = ValueNotifier(false);
  static bool _device = false;

  static Future<void> init() async {
    _device = await Device.call<bool>('power') ?? false;
    refresh();
  }

  static void device(bool v) {
    _device = v;
    refresh();
  }

  static void refresh() =>
      on.value = _device || store.flag('calm', or: false) || WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
}

abstract final class Sound {
  static const _sfx = [
    'intro',
    'boing',
    'trombone',
    'tap',
    'pop',
    'place',
    'tick',
    'send',
    'receive',
    'turn',
    'join',
    'leave',
    'error',
    'win',
    'lose',
    'draw',
    'roll',
    'dice',
    'hop1',
    'hop2',
    'hop3',
    'hop4',
    'hop5',
    'hop6',
    'out',
    'cut',
    'star',
    'home',
    'bite',
    'climb',
    'pour',
  ];

  /// Every clip kept ready. A test checks that each one is in the app.
  static final files = [for (final s in _sfx) 'assets/sfx/$s.mp3'];

  static void init() {
    Device.call<void>('load', files);
    AssetManifest.loadFromAssetBundle(rootBundle).then((m) {
      extra = [
        for (final a in m.listAssets())
          if (_extra.firstMatch(a) case final x?) x[1]!,
      ];
    }, onError: (_) {});
  }

  /// Meme clips, named my-win-Some_name.mp3 (or lose, any, and for Ludo cut, out, six, home, safe).
  /// Any file added is picked up.
  static List<String> extra = const [];
  static final _extra = RegExp(r'^assets/voice/(my-(?:win|lose|any|cut|out|six|home|safe)-\w+)\.mp3$');

  /// Sounds players can send each other, by the second word of the file name.
  static Map<String, Map<String, String>> get groups {
    Map<String, String> of(bool Function(String mood) take) => {
      for (final e in extra)
        if (take(e.split('-')[1])) e: e.split('-').last.replaceAll('_', ' '),
    };
    return {
      'Winning side': of((m) => m != 'lose' && m != 'any' && m != 'safe'),
      'Losing side': {...of((m) => m == 'lose'), 'trombone': 'Sad trombone'},
      'Just for fun': {...of((m) => m == 'any' || m == 'safe'), 'boing': 'Boing'},
    };
  }

  /// Plays one of [groups]. A name this build does not know gives a plain boing.
  static void send(String key) {
    if (extra.contains(key)) return unawaited(play1('assets/voice/$key.mp3'));
    play(_sfx.contains(key) ? key : 'boing');
  }

  static void play(String name, [double volume = .8, int after = 0]) {
    void go() => Device.call<void>('play', {'path': 'assets/sfx/$name.mp3', 'volume': volume});
    if (store.flag('sound')) after == 0 ? go() : Timer(Duration(milliseconds: after), go);
  }

  /// What is left to play, per mood. A clip comes back only after all others had their turn.
  static final Map<String, List<String>> _bags = {};
  static final _last = <String, String>{};

  /// The next clip for [mood], the second word of the file name, or null when there is none.
  static String? deal(String mood) {
    final all = [
      for (final e in extra)
        if (e.startsWith('my-$mood-')) e,
    ];
    if (all.isEmpty) return null;
    final bag = _bags[mood] ??= [];
    if (bag.isEmpty) {
      bag.addAll(all..shuffle());
      // A new round of the bag never starts with the clip just heard.
      if (bag.length > 1 && bag.last == _last[mood]) bag.insert(0, bag.removeLast());
    }
    return _last[mood] = bag.removeLast();
  }

  /// Plays a meme clip that fits the moment, if there is one.
  static bool own(String mood, {int after = 0, int secs = 8}) {
    final pick = store.flag('voice') ? deal(mood) : null;
    if (pick == null) return false;
    Timer(Duration(milliseconds: after), () => _busy ? _waiting = (pick, secs, DateTime.now()) : play1('assets/voice/$pick.mp3', secs));
    return true;
  }

  static Timer? _cut;
  static bool _busy = false;
  static int _run = 0;
  static (String, int, DateTime)? _waiting;

  /// One longer clip, cut after [secs]. The game's own clips wait for the one before to
  /// finish; only the newest waits, and not longer than a few seconds.
  static Future<void> play1(String path, [int secs = 8]) async {
    final run = ++_run;
    _busy = true;
    _cut?.cancel();
    _cut = Timer(Duration(seconds: secs), hush);
    await Device.call<void>('speak', path);
    if (run != _run) return;
    _busy = false;
    _cut?.cancel();
    final next = _waiting;
    _waiting = null;
    if (next != null && DateTime.now().difference(next.$3) < const Duration(seconds: 4)) unawaited(play1('assets/voice/${next.$1}.mp3', next.$2));
  }

  static void hush() => Device.call<void>('hush');
}

abstract final class Buzz {
  static void light() => store.flag('haptics') ? HapticFeedback.selectionClick() : null;
  static void solid() => store.flag('haptics') ? HapticFeedback.mediumImpact() : null;
  static void bad() => store.flag('haptics') ? HapticFeedback.heavyImpact() : null;
}

/// Points from the last match, and a level just reached. Read by the end screen.
final earned = ValueNotifier(0);
final ValueNotifier<int?> leveledUp = ValueNotifier(null);

/// The match just played beat this phone's own best.
final newBest = ValueNotifier(false);

/// What counts as a result in games people play against themselves: points in Tower, and in
/// Sharbat the time for all tables, for each level. Null when there is none.
({String key, int value, bool less})? resultOf(MatchView m, String who) {
  final g = m.g;
  switch (m.kind) {
    case 'tower' when g != null:
      final n = (g['scores'] as Map)[who] as int?;
      final lives = m.opts['lives'] ?? 3;
      // More lives, another record.
      return n == null || n == 0 ? null : (key: lives == 3 ? 'tower' : 'tower$lives', value: n, less: false);
    case 'sort' when g != null:
      final p = (g['places'] as Map)[who] as Map?;
      return p == null || p['done'] != g['tables'] ? null : (key: 'sort${m.opts['level'] ?? 0}', value: p['ms'] as int, less: true);
  }
  return null;
}

/// Saves history and chat for a room, and tells Android it is open.
/// A [passing] room is for people met online: neither it nor they are kept.
T enter<T extends Room>(T room, {bool shared = true, bool passing = false, SavedRoom? saved}) {
  room.passing = passing;
  room.log = saved?.log ?? '${DateTime.now().millisecondsSinceEpoch}';

  /// Rooms made here stay in the list, with who came and what was said last.
  void keep() {
    if (passing || room is! HostRoom || room.net.value != Net.live) return;
    final old = store.rooms.where((r) => r.code == room.code || r.log == room.log).firstOrNull;
    final people = {
      for (final p in [...?old?.people, ...room.players.value])
        if (p.id != room.me.id && !p.isBot) p.id: p,
    };
    final said = room.chat.items.lastOrNull;
    store.keepRoom(
      SavedRoom(
        room.code,
        room.log,
        DateTime.now(),
        people.values.take(8).toList(),
        said == null ? '' : (said.kind == 'text' ? said.body as String : 'Sent a ${said.kind}'),
      ),
    );
  }

  room
    ..onMatchEnd = (m, players) {
      if (!m.all.contains(room.me.id)) return;
      Usage.match(m.kind, friends: players.any((p) => p.id != room.me.id && !p.isBot));
      leveledUp.value = null;
      final mine = resultOf(m, room.me.id);
      newBest.value = mine != null && store.beat(mine.key, mine.value, less: mine.less);
      final before = Level.of(store.score);
      earned.value = store.addMatch(m, players, room.log, room.me.id);
      if (Level.of(store.score) > before) leveledUp.value = Level.of(store.score);
    }
    ..onChatSaved = (c) {
      final p = room.player(c.from);
      if (p != null && !passing) store.logChat(room.log, c, p.name, p.look);
      keep();
    };
  if (shared) {
    room.net.addListener(() {
      final live = room.net.value == Net.live || room.net.value == Net.reconnecting;
      Device.call<void>('room', {'open': live, 'host': room.isHost});
      if (room is GuestRoom) {
        if (room.net.value == Net.live) store.saveRoom(room.code, room.token);
        if (room.net.value == Net.closed) store.saveRoom(null, null);
      }
      keep();
    });
    room.players
      ..addListener(keep)
      ..addListener(() => passing ? null : store.meet([for (final p in room.players.value) p.id == room.me.id || p.isBot ? null : p].nonNulls));
    room.codes.addListener(() {
      if (room is GuestRoom && room.net.value == Net.live) store.saveRoom(room.code, room.token);
      keep();
    });
  }
  currentRoom.value = room;
  return room;
}

/// Opens a room from the list again: same code, same chat.
Future<HostRoom> reopen(SavedRoom r) async {
  final room = newHost()..code = r.code;
  if (store.hasLog(r.log)) room.restore(await store.readLog(r.log));
  return enter(room, saved: r);
}

/// Turns the server on. This phone has one room, so it is always the same code and chat,
/// until the host asks for a new code.
Future<bool> openServer(HostRoom r) async {
  if (r.code.isEmpty && r.chat.items.isEmpty) {
    if (store.rooms.firstOrNull case final mine?) {
      if (store.hasLog(mine.log)) r.restore(await store.readLog(mine.log));
      r
        ..code = mine.code
        ..log = mine.log;
    }
  }
  return r.open();
}

HostRoom newHost() {
  RtcDoor? door;
  BrokerDoor? back;
  return HostRoom(
    store.profile!,
    store.files,
    // Two ways in from the internet: straight to this phone, and through a broker where that is impossible.
    door: (keys, onLink) async {
      final a = (door = RtcDoor(keys, onLink)).open(), b = (back = BrokerDoor(keys, onLink)).open();
      return await b || await a;
    },
    stopDoor: () {
      door?.close();
      back?.close();
    },
  );
}

GuestRoom newGuest(String code) => GuestRoom(store.profile!, store.files, code, dials: [lanDial, rtcDial, brokerDial], patience: const Duration(seconds: 90));

/// How friends reach this phone while no room is open. Follows the app and the room by itself.
abstract final class Reach {
  static Bell? _bell;

  /// Somebody wants to come into the room of this phone, which is closed.
  static final knocks = ValueNotifier(0);

  /// The last friend who called.
  static final ValueNotifier<Ping?> ping = ValueNotifier(null);

  /// The last one who added this phone by its tag.
  static final ValueNotifier<Player?> met = ValueNotifier(null);

  static Lobby? _lobby;

  /// Others with Toli open right now, and whether the line to them stands.
  static final ValueNotifier<(List<Near>, bool)> online = ValueNotifier((const [], false));
  static final _refused = <String>{};

  /// Someone met online who heard a no is not heard again until the app is closed.
  static void refuse(Ping p) {
    p.no();
    if (p.from.no == null) _refused.add(p.from.id);
  }

  static void _called(Ping p) {
    if (currentRoom.value != null || _refused.contains(p.from.id)) return p.no();
    // Whatever they sent along: a tag is for friends.
    p.from.no = null;
    ping.value = p;
  }

  static void _tuneLobby() {
    if (!Device.inFront || !store.flag('seen')) return _lobby?.stop();
    final who = store.guise;
    final lobby = _lobby ??= Lobby(() => store.profile, onPing: _called, number: who.no, id: who.id);
    void show() => online.value = (lobby.people.value, lobby.up.value);
    if (!_shown) {
      _shown = true;
      Listenable.merge([lobby.people, lobby.up]).addListener(show);
    }
    lobby
      ..busy = currentRoom.value != null
      ..start();
  }

  static bool _shown = false;

  static bool _started = false;

  static void start() {
    _started = true;
    AppLifecycleListener(onShow: tune, onHide: tune);
    currentRoom.addListener(tune);
    // A friend's Toli is often closed when the link is opened. Until both are open once, it asks again.
    Timer.periodic(const Duration(seconds: 40), (_) => _greet());
    tune();
  }

  /// Makes a friend of [p], who gave this phone their tag, and lets them know, so they have this one too.
  /// False when they are a friend already.
  static bool add(Player p) {
    if (store.friends.any((f) => f.no == p.no)) return false;
    store
      ..meet([p])
      ..owe(p.no!);
    _greet();
    return true;
  }

  static bool _greeting = false;
  static Future<void> _greet() async {
    final me = store.profile;
    if (me == null || _bell == null || _greeting || !Device.inFront) return;
    _greeting = true;
    try {
      for (final no in store.owed) {
        final p = await Bell.hello(no, me);
        // Taken off the list while it rang: then it stays off.
        if (p == null || !store.owed.contains(no)) continue;
        store
          ..owe(no, done: true)
          ..meet([p]);
        news.value++;
      }
    } finally {
      _greeting = false;
    }
  }

  /// Goes up when a friend's name and face have come in.
  static final news = ValueNotifier(0);

  static void tune() {
    if (!_started || store.profile == null) return;
    _tuneLobby();
    final reach = store.flag('reach');
    Device.call<void>('reach', reach);
    // Behind other apps friends can still ping, unless that is switched off.
    if (!Device.inFront && currentRoom.value == null && !reach) return quiet();
    if (_bell == null) {
      _bell = Bell(store.number, onPing: (p) => ping.value = p, me: () => store.profile, onHello: _met)..start();
      _greet();
    }
    final bell = _bell!;
    bell.watch(currentRoom.value == null ? store.rooms.firstOrNull?.code : null, () => knocks.value++);
  }

  /// Hears nobody until Toli is in front again.
  static void quiet() {
    _bell?.stop();
    _bell = null;
  }

  static void _met(Player p) {
    if (p.no == store.number) return;
    final known = store.friends.any((f) => f.no == p.no);
    store
      ..meet([p])
      ..owe(p.no!, done: true);
    news.value++;
    if (!known) met.value = p;
  }
}

Future<void> exitRoom() async {
  final r = currentRoom.value;
  currentRoom.value = null;
  unawaited(Device.call<void>('room', {'open': false, 'host': false}));
  await r?.leave();
}
