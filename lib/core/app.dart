import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../net/lan.dart';
import '../net/room.dart';
import '../net/rtc.dart';
import 'level.dart';
import 'store.dart';

/// Kept equal to pubspec.yaml by a test.
const appVersion = '1.0.1';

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
  ];
  static const _voices = [
    'oh_no', 'arre_yaar', 'shabash', 'wah', 'your_turn', 'ready', 'draw_now', 'times_up', 'vote', 'you_win', 'tie', //
    'bingo', 'stone', 'paper', 'scissors', 'higher', 'lower', 'last_round', 'welcome', 'level_up', //
    'bhains', 'khatam', 'baap_re', 'kya_tha', 'aag', 'maza', 'king', 'barabar', 'hosh', 'phir_se', 'kismat',
  ];

  /// Every clip kept ready. A test checks that each one is in the app.
  static final files = [
    for (final s in _sfx) 'assets/sfx/$s.mp3',
    for (final v in _voices) 'assets/voice/$v.mp3',
    for (var i = 1; i <= 25; i++) 'assets/voice/n$i.mp3',
  ];

  static void init() {
    Device.call<void>('load', files);
    AssetManifest.loadFromAssetBundle(rootBundle).then((m) {
      extra = [
        for (final a in m.listAssets())
          if (_extra.firstMatch(a) case final x?) x[1]!,
      ];
    }, onError: (_) {});
  }

  /// Clips a private build may carry, named my-win-Some_name.mp3 (or lose, any).
  /// The public app has none.
  static List<String> extra = const [];
  static final _extra = RegExp(r'^assets/voice/(my-(?:win|lose|any)-\w+)\.mp3$');

  /// Sounds players can send each other.
  static Map<String, String> get board => {
    for (final e in extra) e: e.split('-').last.replaceAll('_', ' '),
    'bhains': 'Gayi bhains',
    'khatam': 'Khel khatam',
    'baap_re': 'Baap re',
    'kya_tha': 'Ye kya tha?',
    'aag': 'Aag laga di',
    'maza': 'Maza aa gaya',
    'king': 'King',
    'hosh': 'Hosh uda diye',
    'kismat': 'Kismat kharab',
    'shabash': 'Shabash',
    'arre_yaar': 'Arre yaar',
    'boing': 'Boing',
    'trombone': 'Sad trombone',
  };

  /// Plays one of [board]. A name this build does not know gives a plain boing.
  static void send(String key) {
    if (extra.contains(key)) return play1('assets/voice/$key.mp3');
    if (_voices.contains(key)) return say(key);
    play(_sfx.contains(key) ? key : 'boing');
  }

  static void play(String name, [double volume = .8]) {
    if (store.flag('sound')) Device.call<void>('play', {'path': 'assets/sfx/$name.mp3', 'volume': volume});
  }

  static void say(String name, {int after = 0}) {
    if (!store.flag('voice')) return;
    void go() => Device.call<void>('play', {'path': 'assets/voice/$name.mp3', 'volume': 1.0});
    after == 0 ? go() : Timer(Duration(milliseconds: after), go);
  }

  static Timer? _number;
  static DateTime _numberAt = DateTime(0);

  /// A Bingo number. Can be switched off alone. When calls come quickly, each
  /// waits for the one before, and only the newest is still said.
  static void number(int n) {
    if (!store.flag('numbers')) return;
    _number?.cancel();
    final wait = 1250 - DateTime.now().difference(_numberAt).inMilliseconds;
    _number = Timer(Duration(milliseconds: max(0, wait)), () {
      _numberAt = DateTime.now();
      say('n$n');
    });
  }

  /// After a round: a clip of a private build, or now and then one of the
  /// player's own sounds, takes the place of a voice line. [mood] is win, lose or any.
  static bool own(String mood, {int after = 0}) {
    if (!store.flag('voice')) return false;
    final mine = [for (final f in store.sounds) f.path];
    final all = [
      ...mine,
      for (final e in extra)
        if (e.startsWith('my-any') || e.startsWith('my-$mood')) 'assets/voice/$e.mp3',
    ];
    if (all.isEmpty || extra.isEmpty && Random().nextInt(5) < 2) return false;
    final pick = all[Random().nextInt(all.length)];
    Timer(Duration(milliseconds: after), () => play1(pick));
    return true;
  }

  static Timer? _cut;

  /// One longer clip, cut after eight seconds so it never runs into the next round.
  static void play1(String path) {
    _cut?.cancel();
    Device.call<void>('speak', path);
    _cut = Timer(const Duration(seconds: 8), hush);
  }

  /// Longer speech, one at a time. Completes when it ends or is hushed.
  static Future<void> tell(String name) async => Device.call<void>('speak', 'assets/voice/$name.mp3');
  static void hush() => Device.call<void>('hush');

  static void sayOne(List<String> of, {int after = 0}) => say(of[Random().nextInt(of.length)], after: after);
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
  final log = saved?.log ?? '${DateTime.now().millisecondsSinceEpoch}';

  /// Rooms made here stay in the list, with who came and what was said last.
  void keep() {
    if (room is! HostRoom || room.net.value != Net.live) return;
    final old = store.rooms.where((r) => r.code == room.code).firstOrNull;
    final people = {
      for (final p in [...?old?.people, ...room.players.value])
        if (p.id != room.me.id && !p.isBot) p.id: p,
    };
    final said = room.chat.items.lastOrNull;
    store.keepRoom(
      SavedRoom(
        room.code,
        log,
        DateTime.now(),
        people.values.take(8).toList(),
        said == null ? '' : (said.kind == 'text' ? said.body as String : 'Sent a ${said.kind}'),
      ),
    );
  }

  room
    ..onMatchEnd = (m, players) {
      if (!m.all.contains(room.me.id)) return;
      leveledUp.value = null;
      final before = Level.of(store.score);
      earned.value = store.addMatch(m, players, log, room.me.id);
      if (Level.of(store.score) > before) leveledUp.value = Level.of(store.score);
    }
    ..onChatSaved = (c) {
      final p = room.player(c.from);
      if (p != null) store.logChat(log, c, p.name, p.look);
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
