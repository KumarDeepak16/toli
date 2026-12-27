import 'dart:async';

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
  MediaStream? _mic;

  /// Who has a microphone on right now.
  final Set<String> live = {};

  /// Whose voice this phone plays.
  final Set<String> hearing = {};
  final Set<String> _said = {};

  /// Waiting for a yes or no.
  String? asking;
  bool micOn = false, busy = false;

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

  void answer(bool yes) {
    final who = asking;
    asking = null;
    if (who != null && yes) hear(who);
    if (who != null && !yes) _said.add(who);
    _next();
  }

  void hear(String who) {
    hearing.add(who);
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
            // Someone already allowed does not have to ask again.
            hearing.contains(from) ? room.signal(from, {'k': 'hear'}) : _next();
          } else {
            live.remove(from);
            _said.remove(from);
            if (asking == from) asking = null;
            _close(_in, from);
            _next();
          }
        case 'hear':
          await _offer(from);
        case 'offer' when hearing.contains(from) && d['sdp'] is String:
          _close(_in, from);
          final pc = _in[from] = await createPeerConnection(_ice);
          await pc.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'offer'));
          final a = await _ready(pc, await pc.createAnswer({}));
          room.signal(from, {'k': 'answer', 'sdp': a});
          await Helper.setSpeakerphoneOn(true);
        case 'answer' when d['sdp'] is String:
          await _out[from]?.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'answer'));
        case 'bye':
          _close(_out, from);
      }
    } catch (e) {
      debugPrint('talk: $e');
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
      if (asking == gone) asking = null;
      _close(_in, gone);
      _close(_out, gone);
    }
    if (micOn) {
      for (final fresh in now.difference(_known)) {
        room.signal(fresh, {'k': 'live', 'on': true});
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
