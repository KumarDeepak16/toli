import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'code.dart';
import 'link.dart';
import 'relay.dart';

// STUN only tells a phone its own public address. Where that is not enough, see broker.dart.
const _config = {
  'iceServers': [
    {
      'urls': ['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478'],
    },
  ],
  'sdpSemantics': 'unified-plan',
};

class RtcLink implements Link {
  RtcLink._(this._pc, this._ch) {
    _ch.onMessage = (m) {
      if (m.isBinary && !_in.isClosed) _in.add(m.binary);
    };
    _ch.onDataChannelState = (s) {
      if (s == RTCDataChannelState.RTCDataChannelClosed) close();
    };
    _pc.onConnectionState = (s) {
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed || s == RTCPeerConnectionState.RTCPeerConnectionStateClosed) close();
    };
  }

  final RTCPeerConnection _pc;
  final RTCDataChannel _ch;
  final _in = StreamController<Uint8List>();
  bool _closed = false;

  @override
  bool get relayed => false;

  @override
  Stream<Uint8List> get incoming => _in.stream;

  @override
  void send(Uint8List data) {
    if (!_closed) _ch.send(RTCDataChannelMessage.fromBinary(data)).catchError((_) => close());
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    unawaited(_in.close());
    await _ch.close().catchError((_) {});
    await _pc.close().catchError((_) {});
    await _pc.dispose().catchError((_) {});
  }
}

/// Waits for the network paths, but not forever: some are slow to answer. Once the public
/// address is known the rest rarely adds anything, so a short moment later it goes on.
Future<RTCSessionDescription> _gathered(RTCPeerConnection pc, RTCSessionDescription local) async {
  final done = Completer<void>();
  pc.onIceGatheringState = (s) {
    if (s == RTCIceGatheringState.RTCIceGatheringStateComplete && !done.isCompleted) done.complete();
  };
  pc.onIceCandidate = (c) {
    if (c.candidate?.contains(' srflx ') ?? false) Timer(const Duration(milliseconds: 250), () => done.isCompleted ? null : done.complete());
  };
  await pc.setLocalDescription(local);
  await done.future.timeout(const Duration(milliseconds: 2500), onTimeout: () {});
  return (await pc.getLocalDescription())!;
}

Future<Link> _opened(RTCPeerConnection pc, RTCDataChannel ch) async {
  final link = RtcLink._(pc, ch);
  if (ch.state != RTCDataChannelState.RTCDataChannelOpen) {
    final up = Completer<void>();
    ch.onDataChannelState = (s) {
      if (s == RTCDataChannelState.RTCDataChannelOpen && !up.isCompleted) up.complete();
      if (s == RTCDataChannelState.RTCDataChannelClosed) link.close();
    };
    try {
      await up.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      await link.close();
      rethrow;
    }
  }
  return link;
}

/// Guest side: one sealed offer out, one sealed answer back, then direct.
Future<Link?> rtcDial(RoomKeys keys) async {
  final relay = Relay(keys);
  RTCPeerConnection? pc;
  Timer? again;
  try {
    final sid = randomId(8);
    final answer = Completer<Map<String, dynamic>>();
    final up = await relay.listen(sid, (n) {
      if (!answer.isCompleted && n['sdp'] is String) answer.complete(n);
    });
    if (!up) return null;
    pc = await createPeerConnection(_config);
    final ch = await pc.createDataChannel('toli', RTCDataChannelInit()..ordered = true);
    final offer = await _gathered(pc, await pc.createOffer({}));
    if (!await relay.post('host', {'sid': sid, 'sdp': offer.sdp})) throw TimeoutException('No relay');
    // Relays keep nothing, so a host that was just reconnecting misses a single knock.
    again = Timer.periodic(const Duration(seconds: 4), (_) => answer.isCompleted ? null : relay.post('host', {'sid': sid, 'sdp': offer.sdp}, again: true));
    final a = await answer.future.timeout(const Duration(seconds: 12));
    await pc.setRemoteDescription(RTCSessionDescription(a['sdp'] as String, 'answer'));
    return await _opened(pc, ch);
  } catch (_) {
    await pc?.dispose().catchError((_) {});
    return null;
  } finally {
    again?.cancel();
    relay.close();
  }
}

/// Host side: answers sealed offers while the room is open.
class RtcDoor {
  RtcDoor(RoomKeys keys, this.onLink) : _relay = Relay(keys);
  final Relay _relay;
  final void Function(Link) onLink;
  int _busy = 0;

  /// Knocks already taken, with the answer once there is one. A guest who asks again missed it.
  final Map<String, String?> _taken = {};

  Future<bool> open() => _relay.listen('host', _answer);

  Future<void> _answer(Map<String, dynamic> n) async {
    final sid = n['sid'], sdp = n['sdp'];
    if (sid is! String || !RegExp(r'^[0-9a-f]{16}$').hasMatch(sid) || sdp is! String) return;
    if (_taken.containsKey(sid)) {
      if (_taken[sid] case final a?) await _relay.post(sid, {'sdp': a});
      return;
    }
    if (_busy >= 8) return;
    _taken[sid] = null;
    if (_taken.length > 40) _taken.remove(_taken.keys.first);
    _busy++;
    RTCPeerConnection? pc;
    try {
      pc = await createPeerConnection(_config);
      final channel = Completer<RTCDataChannel>();
      pc.onDataChannel = (c) {
        if (!channel.isCompleted) channel.complete(c);
      };
      await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
      final answer = await _gathered(pc, await pc.createAnswer({}));
      _taken[sid] = answer.sdp;
      await _relay.post(sid, {'sdp': answer.sdp});
      onLink(await _opened(pc, await channel.future.timeout(const Duration(seconds: 20))));
    } catch (_) {
      await pc?.dispose().catchError((_) {});
    } finally {
      _busy--;
    }
  }

  void close() => _relay.close();
}
