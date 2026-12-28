import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/games/game.dart';
import 'package:toli/net/room.dart';
import 'package:toli/net/talk.dart';

import 'net_util.dart';

/// Without a phone there is no sound, but who asks whom can be seen in the notes they send.
class _Wire extends HostRoom {
  _Wire(super.me, super.files);
  final sent = <String>[];
  final notes = StreamController<(String, Json)>.broadcast();
  @override
  Stream<(String, Json)> get signals => notes.stream;
  @override
  void signal(String to, Json d) => sent.add('${d['k']} $to');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('a voice is only heard after a yes, and in a call the next ones come by themselves', () async {
    final r = _Wire(person('Me'), hub()), t = Talk(r);
    Future<void> hear(String from, Json d) async {
      r.notes.add((from, d));
      await Future<void>.delayed(Duration.zero);
    }

    await hear('asha', {'k': 'live', 'on': true});
    expect(t.asking, 'asha');
    expect(r.sent, isEmpty);
    t.answer(true);
    expect(r.sent, ['hear asha']);
    expect(t.connecting('asha'), isTrue, reason: 'said yes, no sound yet');

    await hear('kabir', {'k': 'live', 'on': true});
    expect(t.asking, isNull, reason: 'already in the call');
    expect(r.sent.last, 'hear kabir');
    await t.leave();

    // Out of the call again: nobody is let in without asking.
    r.sent.clear();
    await hear('meera', {'k': 'live', 'on': true});
    expect(t.asking, 'meera');
    expect(r.sent, isEmpty);
    t
      ..answer(false)
      ..dispose();
  });
}
