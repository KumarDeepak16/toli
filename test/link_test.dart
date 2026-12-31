import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/link.dart';
import 'package:toli/net/room.dart';

class Pipe implements Link {
  final _in = StreamController<Uint8List>();
  late Pipe other;
  Uint8List Function(Uint8List)? tamper;
  final List<Uint8List> log = [];
  @override
  bool relayed = false;
  @override
  Stream<Uint8List> get incoming => _in.stream;
  @override
  void send(Uint8List d) {
    log.add(d);
    if (!other._in.isClosed) other._in.add(tamper?.call(d) ?? d);
  }

  @override
  Future<void> close() async {
    if (!_in.isClosed) unawaited(_in.close());
    if (!other._in.isClosed) unawaited(other._in.close());
  }

  static (Pipe, Pipe) pair() {
    final a = Pipe(), b = Pipe();
    a.other = b;
    b.other = a;
    return (a, b);
  }
}

void main() {
  late RoomKeys keys, wrong;
  setUpAll(() async => [keys, wrong] = await Future.wait([RoomKeys.derive('K7M29QXA'), RoomKeys.derive('K7M29QXB')]));

  test('codes: links, spaces, pasted messages, bad input', () {
    for (final ok in [
      'K7M29QXA',
      'k7m2 9qxa',
      ' K7M2-9QXA ',
      'https://toli.1619.in/#K7M29QXA',
      'toli://join/K7M29QXA',
      'Come play! https://toli.1619.in/#K7M29QXA now',
    ]) {
      expect(parseCode(ok), 'K7M29QXA', reason: ok);
    }
    for (final bad in ['', 'K7M2', 'K7M29QX0', 'hello friends', 'https://evil.example/#K7M29QXA']) {
      expect(parseCode(bad), isNull, reason: bad);
    }
    for (var i = 0; i < 200; i++) {
      final c = newCode();
      expect(parseCode(inviteLink(c)), c);
      expect(parseCode(prettyCode(c)), c);
    }
  });

  test('keys: same code agrees, another code shares nothing', () async {
    final again = await RoomKeys.derive('K7M29QXA');
    expect(again.psk, keys.psk);
    expect({keys.topic, keys.path, wrong.topic, wrong.path}, hasLength(4));
  });

  test('messages arrive in order, whatever their size, and never in clear', () async {
    final (a, b) = Pipe.pair();
    final [h, g] = await Future.wait([SecureLink.open(a, keys.psk, host: true), SecureLink.open(b, keys.psk, host: false)]);
    final got = <Object?>[];
    h.onMessage = (m) => got.add(m['n']);
    for (var i = 0; i < 100; i++) {
      g.send({'n': i, 'secret': 'mango lassi' * (i % 10 == 0 ? 20000 : 1)});
    }
    while (got.length < 100) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(got, [for (var i = 0; i < 100; i++) i]);
    expect(b.log.any((p) => String.fromCharCodes(p).contains('mango')), isFalse);
    h.close();
    await g.done;
  });

  test('wrong code is refused', () async {
    final (a, b) = Pipe.pair();
    final r = await Future.wait([
      SecureLink.open(a, keys.psk, host: true).then((_) => 'in', onError: (_) => 'out'),
      SecureLink.open(b, wrong.psk, host: false).then((_) => 'in', onError: (_) => 'out'),
    ]);
    expect(r, ['out', 'out']);
  });

  test('edited and replayed packets end the link', () async {
    for (final replay in [false, true]) {
      final (a, b) = Pipe.pair();
      final [h, g] = await Future.wait([SecureLink.open(a, keys.psk, host: true), SecureLink.open(b, keys.psk, host: false)]);
      final got = <Object?>[];
      h.onMessage = (m) => got.add(m['n']);
      g.send({'n': 1});
      while (got.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      if (replay) {
        a._in.add(b.log.last);
      } else {
        b.tamper = (d) => Uint8List.fromList(d)..[3] ^= 1;
        g.send({'n': 2});
      }
      await h.done.timeout(const Duration(seconds: 3));
      expect(got, [1]);
    }
  });

  test('some names are reserved until something is added', () {
    for (final n in ['Deepak', 'deepak', 'VIVU', 'Rara']) {
      expect(reserved(n), isTrue, reason: n);
    }
    expect(opensName('Deepak', ''), isFalse);
    expect(opensName('Deepak', 'ABCDEFG'), isFalse);
    for (final n in ['Deepak01', 'Deepak★', 'ItsDeepak', 'PixelPickle', 'Asha']) {
      expect(reserved(n), isFalse, reason: n);
    }
  });

  test('profiles, files and chat from other phones are checked', () {
    expect(cleanName('  Asha \u202e  K '), 'AshaK');
    for (final bad in [null, 5, '', '   ', 'x' * 15]) {
      expect(cleanName(bad), isNull);
    }
    expect(cleanLook([1, 2, 3]), isNull);
    expect(cleanLook([1, 2, 3, 4, 99]), isNull);
    expect(cleanLook([1, 2, 3, 4, 5]), hasLength(5));
    expect(cleanLook(List.filled(13, 31)), hasLength(13));
    expect(cleanLook(List.filled(12, 1)), isNull);
    expect(cleanLook([...List.filled(12, 1), -1]), isNull);
    final id = randomId();
    expect(FileMeta.parse({'id': '../../etc', 'name': 'a', 'size': 1, 'mime': 'x'}), isNull);
    expect(FileMeta.parse({'id': id, 'name': 'a', 'size': -1, 'mime': 'x'}), isNull);
    expect(FileMeta.parse({'id': id, 'name': '../../a/b.txt', 'size': 1, 'mime': 'x'})!.name, isNot(contains('/')));
    for (final (k, b) in [
      ('text', ''),
      ('text', 'x' * 2001),
      ('sticker', 99),
      ('doodle', <int>[]),
      (
        'doodle',
        [
          [1],
        ],
      ),
      ('nope', 'x'),
    ]) {
      expect(ChatMsg.parse({'id': id, 'from': 'a', 'k': k, 'b': b}), isNull, reason: k);
    }
  });
}
