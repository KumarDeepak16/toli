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
const appVersion = '1.0.0';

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
  static const _sfx = ['intro', 'tap', 'pop', 'place', 'tick', 'send', 'receive', 'turn', 'join', 'leave', 'error', 'win', 'lose', 'draw', 'roll'];
  static const _voices = [
    'oh_no', 'arre_yaar', 'shabash', 'wah', 'your_turn', 'ready', 'draw_now', 'times_up', 'vote', 'you_win', 'tie', //
    'bingo', 'stone', 'paper', 'scissors', 'higher', 'lower', 'last_round', 'welcome', 'level_up',
  ];

  static void init() => Device.call<void>('load', [
    for (final s in _sfx) 'assets/sfx/$s.mp3',
    for (final v in _voices) 'assets/voice/$v.mp3',
    for (var i = 1; i <= 25; i++) 'assets/voice/n$i.mp3',
  ]);

  static void play(String name, [double volume = .8]) {
    if (store.flag('sound')) Device.call<void>('play', {'path': 'assets/sfx/$name.mp3', 'volume': volume});
  }

  static void say(String name, {int after = 0}) {
    if (!store.flag('voice')) return;
    void go() => Device.call<void>('play', {'path': 'assets/voice/$name.mp3', 'volume': 1.0});
    after == 0 ? go() : Timer(Duration(milliseconds: after), go);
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
T enter<T extends Room>(T room, {bool shared = true}) {
  final log = '${DateTime.now().millisecondsSinceEpoch}';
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
    };
  if (shared) {
    room.net.addListener(() {
      final live = room.net.value == Net.live || room.net.value == Net.reconnecting;
      Device.call<void>('room', {'open': live, 'host': room.isHost});
      if (room is GuestRoom) {
        if (room.net.value == Net.live) store.saveRoom(room.code, room.token);
        if (room.net.value == Net.closed) store.saveRoom(null, null);
      }
    });
  }
  currentRoom.value = room;
  return room;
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
