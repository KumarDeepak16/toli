import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart' show SimpleKeyPair;

import '../games/game.dart' show Json;
import 'broker.dart';
import 'code.dart';
import 'link.dart' show openFor, sealFor;
import 'relay.dart';
import 'room.dart';

/// Someone who wants you in their room. [no] tells them that you will not come.
typedef Ping = ({Player from, String code, void Function() no});

/// A link that makes [me] a friend on the phone that opens it. All of it sits after '#', so the
/// website never sees it.
String tagLink(Player me) => '$site/#tag=${me.no}&n=${Uri.encodeComponent(me.name)}&l=${me.look.join('-')}';

/// The friend in a tag link, in a message around one, or in a bare tag. The name and the face are
/// only there in a link; both are checked like everything that comes from outside.
Player? parseTag(String text) {
  final link = RegExp(r'(?:toli\.1619\.in/?(?:\?web)?#|toli://join/)tag=([1-9]\d{9})(?!\d)([^\s]*)', caseSensitive: false).firstMatch(text);
  final no = link?[1] ?? cleanNumber(text.trim());
  if (no == null) return null;
  String? part(String key) => RegExp('&$key=([^&]*)').firstMatch(link?[2] ?? '')?[1];
  String? name;
  try {
    name = Uri.decodeComponent(part('n') ?? '');
  } on ArgumentError {
    // A name cut short on the way. The tag is what counts.
  } on FormatException {
    // The same, in the middle of a letter.
  }
  return Player(
    randomId(),
    cleanName(name) ?? 'Friend',
    cleanLook([for (final n in (part('l') ?? '').split('-')) int.tryParse(n)]) ?? const [3, 3, 0, 1, 0],
    no: no,
  );
}

/// How long a caller waits for a yes.
const callLasts = Duration(seconds: 50);

/// Lets friends reach this phone while Toli runs: by its number, and by a knock on its closed
/// room. Nothing is stored anywhere, so a phone that is off hears nothing.
class Bell {
  Bell(this.number, {required this.onPing, this.me, this.onHello, this.brokers, this.keys});
  final String number;
  final void Function(Ping) onPing;

  /// Someone added this phone by its tag. The answer tells them who [me] is.
  final void Function(Player)? onHello;
  final Player? Function()? me;
  final List<Broker>? brokers;

  /// With these, only calls sealed for this phone count.
  final SimpleKeyPair? keys;
  Relay? _relay;
  void Function()? _door;
  String? _code, _last;
  bool _on = false;

  static Future<RoomKeys> _keys(String number) => RoomKeys.derive('number $number');

  Future<void> start() async {
    if (_on) return;
    _on = true;
    final keys = await _keys(number);
    if (!_on || _relay != null) return;
    final relay = _relay = Relay(keys, web: false, brokers: brokers);
    await relay.listen('bell', (note) async {
      var n = note;
      if (this.keys case final own?) {
        final text = await openFor(own, note['x']);
        if (text == null || jsonDecode(text) is! Json) return;
        n = jsonDecode(text) as Json;
      }
      final p = Player.parse(n), code = parseCode('${n['code']}'), sid = n['sid'];
      final hello = n['hello'] == true && p?.no != null;
      if (p == null || code == null && !hello || sid is! String || !RegExp(r'^[0-9a-f]{16}$').hasMatch(sid)) return;
      relay.post(sid, {'ok': true, if (hello) 'me': ?me?.call()?.toJson()});
      // The caller asks again until the answer is through.
      if (sid == _last) return;
      _last = sid;
      hello ? onHello?.call(p) : onPing((from: p, code: code!, no: () => relay.post(sid, {'no': true}).ignore()));
    });
  }

  /// Hears knocks on the room [code] of this phone while it is closed. Null stops that.
  Future<void> watch(String? code, void Function() onKnock) async {
    if (code == _code) return;
    _code = code;
    _door?.call();
    _door = null;
    if (code == null) return;
    final keys = await RoomKeys.derive(code);
    if (_code == code) _door = BrokerDoor.bell(keys, onKnock, brokers: brokers);
  }

  void stop() {
    _on = false;
    _relay?.close();
    _relay = null;
    watch(null, () {});
  }

  /// Calls the phone with [number] into the room [code]. False when it does not answer.
  /// [onNo] runs when whoever holds it says no, within a minute.
  /// [half] is the open half of their key, for someone met online.
  static Future<bool> ring(String number, Player me, String code, {List<Broker>? brokers, void Function()? onNo, String? half}) async =>
      await _call(number, {...me.toJson(), 'code': code}, brokers, onNo, half) != null;

  /// Tells the phone with [number] that [me] added it, and returns who it is. Null when it does not answer.
  static Future<Player?> hello(String number, Player me, {List<Broker>? brokers}) async {
    final p = Player.parse((await _call(number, {...me.toJson(), 'hello': true}, brokers))?['me']);
    return p?.no == number ? p : null;
  }

  static Future<Json?> _call(String number, Json about, List<Broker>? brokers, [void Function()? onNo, String? half]) async {
    final relay = Relay(await _keys(number), web: false, brokers: brokers), sid = randomId(8), heard = Completer<Json?>();
    Timer? again;
    try {
      void hear(Json n) {
        if (n['ok'] == true && !heard.isCompleted) heard.complete(n);
        if (n['no'] == true) onNo?.call();
      }

      if (!await relay.listen(sid, hear)) return null;
      final Json all = {...about, 'sid': sid}, note = half == null ? all : {'x': await sealFor(half, jsonEncode(all))};
      unawaited(relay.post('bell', note));
      again = Timer.periodic(const Duration(seconds: 2), (_) => relay.post('bell', note));
      return await heard.future.timeout(const Duration(seconds: 7), onTimeout: () => null);
    } finally {
      again?.cancel();
      onNo != null && heard.isCompleted ? Timer(const Duration(minutes: 1), relay.close) : relay.close();
    }
  }
}
