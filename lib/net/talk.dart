import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'code.dart';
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
  final Map<String, _Line> _out = {}, _in = {};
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

  /// Agreed, but the sound is not through yet.
  bool connecting(String who) {
    if ((levels.value[who] ?? 0) > 0) return false;
    return hearing.contains(who) && live.contains(who) ? !(_in[who]?.up ?? false) : _out[who]?.up == false;
  }

  /// No direct way between the two phones was found.
  final Set<String> blocked = {};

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
      await beside();
      _mic = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
        'video': false,
      });
      micOn = true;
      hush = false;
      open.value = true;
      room.signal('*', {'k': 'live', 'on': true});
      // Joining a call means hearing the people in it, without one more question for each.
      asking = null;
      for (final p in live.where((p) => !hearing.contains(p) && !_said.contains(p)).toList()) {
        _listen(p);
      }
      return null;
    } catch (_) {
      return 'Toli needs the microphone for this. Allow it in system settings';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// The song everyone hears goes on under the voices, instead of being paused by them.
  static Future<void> beside() => Helper.setAndroidAudioConfiguration(AndroidAudioConfiguration(manageAudioFocus: false));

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
    muted.remove(who);
    open.value = true;
    _listen(who);
  }

  void _listen(String who) {
    hearing.add(who);
    _tries.remove(who);
    _call(who);
  }

  final Map<String, int> _tries = {};
  final Map<String, Timer> _waits = {};

  /// Asks for the voice of [who], and again when nothing came through.
  void _call(String who) {
    final n = _tries[who] = (_tries[who] ?? 0) + 1;
    blocked.remove(who);
    room.signal(who, {'k': 'hear'});
    _waits.remove(who)?.cancel();
    _waits[who] = Timer(const Duration(seconds: 8), () {
      if (!hearing.contains(who) || !live.contains(who) || (_in[who]?.up ?? false)) return;
      if (n < 3) return _call(who);
      blocked.add(who);
      notifyListeners();
    });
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

  final Map<String, Future<void>> _queue = {};

  /// One note after another for each person: a path may arrive while its line is still being made.
  void _on(String from, Map<String, dynamic> d) => _queue[from] = (_queue[from] ?? Future.value()).then((_) => _gone ? null : _take(from, d));

  Future<void> _take(String from, Map<String, dynamic> d) async {
    try {
      switch (d['k']) {
        case 'live':
          if (d['on'] == true) {
            live.add(from);
            d['m'] == true ? silent.add(from) : silent.remove(from);
            // Someone already allowed does not have to ask again.
            if (hearing.contains(from) || joined && !_said.contains(from)) {
              _listen(from);
            } else {
              _next();
            }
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
        case 'offer' when hearing.contains(from) && d['sdp'] is String && d['n'] is String:
          _close(_in, from);
          await beside();
          final line = _in[from] = await _open(from, d['n'] as String, mine: false);
          await line.pc.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'offer'));
          _heard[from] = await line.pc.getReceivers();
          _apply(from);
          final a = await line.pc.createAnswer({});
          room.signal(from, {'k': 'answer', 'n': line.id, 'sdp': a.sdp});
          await line.pc.setLocalDescription(a);
          await Helper.setSpeakerphoneOnButPreferBluetooth();
          _measure();
        case 'answer' when d['sdp'] is String && _out[from]?.id == d['n']:
          await _out[from]!.pc.setRemoteDescription(RTCSessionDescription(d['sdp'] as String, 'answer'));
          _measure();
          notifyListeners();
        case 'ice' when d['c'] is List:
          // From the one who speaks to the one who listens, or back.
          final line = d['mine'] == true ? _in[from] : _out[from];
          if (line == null || line.id != d['n']) return;
          for (final c in d['c'] as List) {
            if (c case [final String path, final String? mid, final int? at]) await line.pc.addCandidate(RTCIceCandidate(path, mid, at));
          }
        case 'bye':
          _close(_out, from);
          notifyListeners();
      }
    } catch (e) {
      debugPrint('talk: $e');
    }
  }

  /// A new line. Its network paths are sent as they are found, a few at a time, so nobody waits
  /// for the slowest one.
  Future<_Line> _open(String who, String id, {required bool mine}) async {
    final line = _Line(id, await createPeerConnection(_ice)), lines = mine ? _out : _in, found = <List<Object?>>[];
    line.pc
      ..onIceCandidate = (c) {
        if (c.candidate == null || c.candidate!.isEmpty) return;
        found.add([c.candidate, c.sdpMid, c.sdpMLineIndex]);
        line.post ??= Timer(const Duration(milliseconds: 40), () {
          line.post = null;
          room.signal(who, {
            'k': 'ice',
            'n': id,
            'mine': mine,
            'c': [...found],
          });
          found.clear();
        });
      }
      ..onConnectionState = (s) {
        if (lines[who] != line) return;
        line.up = s == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
        if (line.up && !mine) blocked.remove(who);
        // A line that broke is asked for again, as long as both still want it.
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed && !mine && hearing.contains(who) && live.contains(who) && !blocked.contains(who)) {
          _close(_in, who);
          if ((_tries[who] ?? 0) < 3) _call(who);
        }
        if (line.up) _tries.remove(who);
        notifyListeners();
      };
    return line;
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
      Future<double> loud(_Line? line, String type) async {
        for (final r in await line?.pc.getStats() ?? const <StatsReport>[]) {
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
    final line = _out[to] = await _open(to, randomId(4), mine: true);
    for (final t in mic.getAudioTracks()) {
      await line.pc.addTrack(t, mic);
    }
    final o = await line.pc.createOffer({'offerToReceiveAudio': false});
    room.signal(to, {'k': 'offer', 'n': line.id, 'sdp': o.sdp});
    await line.pc.setLocalDescription(o);
  }

  static const _ice = {
    'iceServers': [
      {
        'urls': ['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478'],
      },
    ],
    'sdpSemantics': 'unified-plan',
  };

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

  void _close(Map<String, _Line> m, String who) => m.remove(who)?.close();

  bool _gone = false;

  @override
  void dispose() {
    _gone = true;
    for (final t in _waits.values) {
      t.cancel();
    }
    room.players.removeListener(_onPlayers);
    _sub.cancel();
    _meter?.cancel();
    _meter = null;
    for (final t in _mic?.getTracks() ?? const <MediaStreamTrack>[]) {
      t.stop();
    }
    _mic?.dispose();
    for (final l in [..._out.values, ..._in.values]) {
      l.close();
    }
    super.dispose();
  }
}

/// One voice in one direction.
class _Line {
  _Line(this.id, this.pc);

  /// Tells notes for this line from late ones for the line before it.
  final String id;
  final RTCPeerConnection pc;
  bool up = false;
  Timer? post;

  void close() {
    post?.cancel();
    pc
      ..onConnectionState = null
      ..onIceCandidate = null
      ..dispose().ignore();
  }
}
