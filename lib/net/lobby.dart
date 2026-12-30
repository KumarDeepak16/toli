import 'dart:async';
import 'dart:math';

import 'package:cryptography/cryptography.dart' show SimpleKeyPair, X25519;
import 'package:flutter/foundation.dart';

import 'bell.dart';
import 'broker.dart';
import 'code.dart';
import 'link.dart' show openHalf;
import 'relay.dart';
import 'room.dart';

/// Someone with Toli open. Their number is made for a few hours only, so it is never their tag.
/// [half] seals what is meant for them alone.
typedef Near = ({Player who, bool busy, String half});

/// Tells two people with the same name apart.
String markOf(String no) => '#${no.substring(no.length - 2)}';

/// Everyone who has Toli open right now. Each phone says so itself, over the brokers, and nothing
/// is stored anywhere: who stops saying it is gone within a minute.
/// shortcut: every phone hears every other one, fine for some hundred at once, then it needs parts.
class Lobby {
  Lobby(this.me, {required this.onPing, String? number, String? id, this.brokers, this.every = const Duration(seconds: 20)})
    : number = number ?? newNumber(),
      id = id ?? randomId();
  final Player? Function() me;
  final void Function(Ping) onPing;
  final List<Broker>? brokers;
  final Duration every;

  static const _most = 200;

  /// Who this phone is here.
  final String number, id;

  /// Free ones first, then by name.
  final ValueNotifier<List<Near>> people = ValueNotifier(const []);

  /// The line stands. Until then nobody can be seen, and that says nothing about who is there.
  final ValueNotifier<bool> up = ValueNotifier(false);
  final Map<String, (Near, DateTime)> _all = {};
  final Future<SimpleKeyPair> _keys = X25519().newKeyPair();
  String _half = '';
  Relay? _relay;
  Bell? _bell;
  Timer? _beat, _answer, _watch;
  bool _on = false, _busy = false;

  /// In a room, so not free to play.
  set busy(bool v) {
    if (_busy == v) return;
    _busy = v;
    _say();
  }

  Future<void> start() async {
    if (_on) return;
    _on = true;
    final keys = await RoomKeys.derive('everyone with toli open'), own = await _keys;
    _half = await openHalf(own);
    if (!_on || _relay != null) return;
    _bell = Bell(number, onPing: onPing, brokers: brokers, keys: own)..start();
    final relay = _relay = Relay(keys, web: false, brokers: brokers);
    _beat = Timer.periodic(every, (_) {
      _say();
      _tidy();
    });
    await relay.listen('here', _hear);
    if (_relay != relay) return;
    void look() {
      final now = relay.brokers.any((b) => b.up);
      if (now && !up.value) _say(fresh: true);
      up.value = now;
    }

    look();
    _watch = Timer.periodic(const Duration(seconds: 2), (_) => look());
  }

  void stop() {
    if (!_on) return;
    _on = false;
    _beat?.cancel();
    _watch?.cancel();
    _answer?.cancel();
    _answer = null;
    up.value = false;
    _bell?.stop();
    final relay = _relay;
    _relay = _bell = null;
    _all.clear();
    people.value = const [];
    if (relay != null) relay.post('here', {'no': number, 'gone': true}).whenComplete(relay.close).ignore();
  }

  void _say({bool fresh = false}) {
    final p = me();
    if (p == null) return;
    _relay?.post('here', {'no': number, 'id': id, 'name': p.name, 'look': p.look, 'half': _half, if (_busy) 'busy': true, if (fresh) 'new': true}).ignore();
  }

  void _hear(Map<String, dynamic> n) {
    final no = cleanNumber(n['no']);
    if (!_on || no == null || no == number) return;
    if (n['gone'] == true) {
      if (_all.remove(no) != null) _show();
      return;
    }
    final p = Player.parse({'id': n['id'], 'name': n['name'], 'look': n['look']});
    final half = n['half'];
    if (half is! String || !RegExp(r'^[\w-]{43}=$').hasMatch(half)) return;
    if (p == null || !isId(p.id) || !_all.containsKey(no) && _all.length >= _most) return;
    _all[no] = ((who: p..no = no, busy: n['busy'] == true, half: half), DateTime.now());
    _show();
    // Someone new hears from all of us soon, but not all at the same moment.
    if (n['new'] == true) {
      _answer ??= Timer(Duration(milliseconds: Random().nextInt(every.inMilliseconds ~/ 10 + 1)), () {
        _answer = null;
        _say();
      });
    }
  }

  void _tidy() {
    final before = _all.length, old = DateTime.now().subtract(every * 2.6);
    _all.removeWhere((_, x) => x.$2.isBefore(old));
    if (_all.length != before) _show();
  }

  void _show() =>
      people.value = [for (final (near, _) in _all.values) near]..sort((a, b) => a.busy == b.busy ? a.who.name.compareTo(b.who.name) : (a.busy ? 1 : -1));
}
