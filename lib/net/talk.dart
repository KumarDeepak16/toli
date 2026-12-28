import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'room.dart';

/// Live voice. The speaker's phone sends sound straight to each listener,
/// and nobody hears anything until they say yes.
class Talk extends ChangeNotifier {
  Talk(this.room) {
    _sub = room.signals.listen((s) => _on(s.$1, s.$2));
    room.players.addListener(_onPlayers);
    _known = {for (final p in room.players.value) p.id};
  }

  final Room room;
  late final StreamSubscription<(String, Map<String, dynamic>)> _sub;
  late Set<String> _known;
  final Map<String, RTCPeerConnection> _out = {}, _in = {};
  final Map<String, List<RTCRtpReceiver>> _heard = {};
  MediaStream? _mic;

  /// Who has a microphone on right now.
  final Set<String> live = {};

  /// Whose voice this phone plays.
  final Set<String> hearing = {};
  final Set<String> _said = {};

  /// Silenced on this phone only. They stay connected, so sound is back at once.
  final Set<String> muted = {};

  /// Microphone on, but silenced by its owner.
  final Set<String> silent = {};

  /// How loud each voice is right now, 0 to 1. Changes about five times a second.
  final ValueNotifier<Map<String, double>> levels = ValueNotifier(const {});
  Timer? _meter;

  /// The floating panel with everyone in the call.
  final ValueNotifier<bool> open = ValueNotifier(false);

  /// Part of the call: talking, or listening to someone.
  bool get joined => micOn || hearing.any(live.contains);

  /// Who plays the voice of this phone.
  Iterable<String> get listeners => _out.keys;

  /// Waiting for a yes or no.
  String? asking;
  bool micOn = false, busy = false, hush = false;

  /// Turns the microphone on or off. Returns a reason when it cannot.
  Future<String?> toggle() async {
    if (busy) return null;
    if (micOn) {
      await quiet();
      return null;
    }
    busy = true;
    notifyListeners();
    try {
      _mic = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
        'video': false,
      });
      micOn = true;
      hush = false;
      open.value = true;
      room.signal('*', {'k': 'live', 'on': true});
      return null;
    } catch (_) {
      return 'Toli needs the microphone for this. Allow it in system settings';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> quiet() async {
    if (!micOn) return;
    micOn = false;
    room.signal('*', {'k': 'live', 'on': false});
    final mic = _mic;
    _mic = null;
    for (final p in [..._out.keys]) {
      _close(_out, p);
    }
    for (final t in mic?.getTracks() ?? const <MediaStreamTrack>[]) {
      await t.stop();
    }
    await mic?.dispose();
    notifyListeners();
  }

  /// Silences the own microphone without leaving.
  void setHush(bool on) {
    hush = on;
    for (final t in _mic?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !on;
    }
    room.signal('*', {'k': 'silent', 'on': on});
    notifyListeners();
  }

  /// Silences one voice on this phone.
  void setMuted(String who, bool on) {
    on ? muted.add(who) : muted.remove(who);
    _apply(who);
    notifyListeners();
  }

  void _apply(String who) {
    for (final r in _heard[who] ?? const <RTCRtpReceiver>[]) {
      r.track?.enabled = !muted.contains(who);
    }
  }

  /// Out of the call: microphone off, and nobody is heard any more.
  Future<void> leave() async {
    for (final p in [...hearing]) {
      _said.add(p);
      mute(p);
    }
    open.value = false;
    await quiet();
  }

  void answer(bool yes) {
    final who = asking;
    asking = null;
    if (who != null && yes) hear(who);
    if (who != null && !yes) _said.add(who);
    _next();
  }

  void hear(String who) {
    hearing.add(who);
    muted.remove(who);
    open.value = true;
    room.signal(who, {'k': 'hear'});
    notifyListeners();
  }

  void mute(String who) {
    hearing.remove(who);
    _close(_in, who);
    room.signal(who, {'k': 'bye'});
    notifyListeners();
  }

  void _next() {
    asking ??= live.where((p) => !hearing.contains(p) && !_said.contains(p)).firstOrNull;
    notifyListeners();
  }

  Future<void> _on(String from, Map<String, dynamic> d) async {
    try {
      switch (d['k']) {
        case 'live':
          if (d['on'] == true) {
            live.add(from);
            d['m'] == true ? silent.add(from) : silent.remove(from);
            // Someone already allowed does not have to ask again.
            hearing.contains(from) ? room.signal(from, {'k': 'hear'}) : _next();
          } else {
            live.remove(from);
            silent.remove(from);
            _said.remove(from);
            if (asking == from) asking = null;
            _close(_in, from);
            _next();
          }
        case 'silent' when live.contains(from):
          d['on'] == true ? silent.add(from) : silent.remove(from);
          notifyListeners();
        case 'hear':
          await _offer(from);
        case 'offer' when hearing.contains(from) && d['sdp'] is String:
          _close(_in, from);
          final pc = _in[from] = await createPeerConnection(_ice);
          pc.onConnectionState = (s) => _again(from, pc, s);
          await pc.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'offer'));
          _heard[from] = await pc.getReceivers();
          _apply(from);
          final a = await _ready(pc, await pc.createAnswer({}));
          room.signal(from, {'k': 'answer', 'sdp': a});
          await Helper.setSpeakerphoneOnButPreferBluetooth();
          _measure();
        case 'answer' when d['sdp'] is String:
          await _out[from]?.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'answer'));
          _measure();
          notifyListeners();
        case 'bye':
          _close(_out, from);
          notifyListeners();
      }
    } catch (e) {
      debugPrint('talk: $e');
    }
  }

  /// A line that broke is asked for again, as long as both still want it.
  void _again(String from, RTCPeerConnection pc, RTCPeerConnectionState s) {
    if (s != RTCPeerConnectionState.RTCPeerConnectionStateFailed || _in[from] != pc) return;
    _close(_in, from);
    if (hearing.contains(from) && live.contains(from)) room.signal(from, {'k': 'hear'});
  }

  /// Reads how loud everyone is, only while a line is up.
  void _measure() => _meter ??= Timer.periodic(const Duration(milliseconds: 200), (_) => _read());

  bool _reading = false;
  Future<void> _read() async {
    if (_in.isEmpty && _out.isEmpty) {
      _meter?.cancel();
      _meter = null;
      levels.value = const {};
      return;
    }
    if (_reading) return;
    _reading = true;
    try {
      Future<double> loud(RTCPeerConnection? pc, String type) async {
        for (final r in await pc?.getStats() ?? const <StatsReport>[]) {
          if (r.type == type && r.values['audioLevel'] is num) return (r.values['audioLevel'] as num).toDouble();
        }
        return 0;
      }

      final next = <String, double>{};
      for (final MapEntry(key: who, value: pc) in {..._in}.entries) {
        next[who] = muted.contains(who) ? 0 : await loud(pc, 'inbound-rtp');
      }
      if (micOn && !hush) next[room.me.id] = await loud(_out.values.firstOrNull, 'media-source');
      // Up at once, down softly. Speech is quiet on this scale, so it is spread out.
      if (_meter != null) {
        levels.value = {for (final e in next.entries) e.key: max(min(1, sqrt(e.value) * 1.6), (levels.value[e.key] ?? 0) * .55)};
      }
    } catch (_) {
      // A line that is just closing has no numbers.
    } finally {
      _reading = false;
    }
  }

  Future<void> _offer(String to) async {
    final mic = _mic;
    if (mic == null) return;
    _close(_out, to);
    final pc = _out[to] = await createPeerConnection(_ice);
    for (final t in mic.getAudioTracks()) {
      await pc.addTrack(t, mic);
    }
    room.signal(to, {
      'k': 'offer',
      'sdp': await _ready(pc, await pc.createOffer({'offerToReceiveAudio': false})),
    });
  }

  static const _ice = {
    'iceServers': [
      {
        'urls': ['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478'],
      },
    ],
    'sdpSemantics': 'unified-plan',
  };

  static Future<String> _ready(RTCPeerConnection pc, RTCSessionDescription local) async {
    final done = Completer<void>();
    pc.onIceGatheringState = (s) {
      if (s == RTCIceGatheringState.RTCIceGatheringStateComplete && !done.isCompleted) done.complete();
    };
    await pc.setLocalDescription(local);
    await done.future.timeout(const Duration(milliseconds: 1800), onTimeout: () {});
    return (await pc.getLocalDescription())!.sdp!;
  }

  void _onPlayers() {
    final now = {
      for (final p in room.players.value)
        if (p.online && !p.isBot) p.id,
    };
    for (final gone in _known.difference(now)) {
      live.remove(gone);
      silent.remove(gone);
      if (asking == gone) asking = null;
      _close(_in, gone);
      _close(_out, gone);
    }
    if (micOn) {
      for (final fresh in now.difference(_known)) {
        room.signal(fresh, {'k': 'live', 'on': true, 'm': hush});
      }
    }
    _known = now;
    notifyListeners();
  }

  void _close(Map<String, RTCPeerConnection> m, String who) => m.remove(who)?.dispose().ignore();

  @override
  void dispose() {
    room.players.removeListener(_onPlayers);
    _sub.cancel();
    _meter?.cancel();
    _meter = null;
    for (final t in _mic?.getTracks() ?? const <MediaStreamTrack>[]) {
      t.stop();
    }
    _mic?.dispose();
    for (final pc in [..._out.values, ..._in.values]) {
      pc.dispose().ignore();
    }
    super.dispose();
  }
}
