import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../net/lan.dart';
import '../net/room.dart';
import '../net/rtc.dart';
import 'level.dart';
import 'store.dart';
import 'usage.dart';

/// Kept equal to pubspec.yaml by a test.
const appVersion = '1.2.0';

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
  static bool get inFront =>
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused && WidgetsBinding.instance.lifecycleState != AppLifecycleState.hidden;
}

/// True when motion should be light: battery saver, a weak phone, the system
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

/// Saves history and chat for a room, and tells Android it is open.
T enter<T extends Room>(T room, {bool shared = true, SavedRoom? saved}) {
  room.log = saved?.log ?? '${DateTime.now().millisecondsSinceEpoch}';

  /// Rooms made here stay in the list, with who came and what was said last.
  void keep() {
    if (room is! HostRoom || room.net.value != Net.live) return;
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
      final before = Level.of(store.score);
      earned.value = store.addMatch(m, players, room.log, room.me.id);
      if (Level.of(store.score) > before) leveledUp.value = Level.of(store.score);
    }
    ..onChatSaved = (c) {
      final p = room.player(c.from);
      if (p != null) store.logChat(room.log, c, p.name, p.look);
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
    room.players.addListener(keep);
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
  return HostRoom(store.profile!, store.files, door: (keys, onLink) => (door = RtcDoor(keys, onLink)).open(), stopDoor: () => door?.close());
}

GuestRoom newGuest(String code) => GuestRoom(store.profile!, store.files, code, dials: [lanDial, rtcDial]);

Future<void> exitRoom() async {
  final r = currentRoom.value;
  currentRoom.value = null;
  unawaited(Device.call<void>('room', {'open': false, 'host': false}));
  await r?.leave();
}
