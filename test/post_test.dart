import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/app.dart';
import 'package:toli/core/post.dart';
import 'package:toli/core/store.dart';
import 'package:toli/core/wav.dart';
import 'package:toli/net/code.dart';
import 'package:toli/net/room.dart';

import 'net_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  Directory temp() => Directory.systemTemp.createTempSync('toli_post_');

  test('clips are dealt like cards: all of them before any comes again', () {
    Sound.extra = ['my-win-A', 'my-win-B', 'my-win-C', 'my-win-D', 'my-lose-X', 'my-any-Y'];
    addTearDown(() => Sound.extra = const []);
    String? before;
    for (var round = 0; round < 50; round++) {
      final hand = [for (var i = 0; i < 4; i++) Sound.deal('win')!];
      expect(hand.toSet(), hasLength(4));
      expect(hand.first, isNot(before), reason: 'not twice in a row, even across rounds');
      before = hand.last;
    }
    expect(Sound.deal('lose'), 'my-lose-X', reason: 'losers only get losing clips');
    expect(Sound.deal('six'), isNull);
  });

  test('turning a recording around twice gives it back', () {
    final w = Wav.parse(tone(1601))!, back = Wav.parse(w.reversed())!;
    expect(back.bytes, isNot(w.bytes));
    expect(back.reversed(), w.bytes);
    expect(w.length.inMilliseconds, 100);
    expect(w.bars(20), everyElement(inInclusiveRange(0, 1)));
    final loud = Wav.parse(w.louder())!;
    expect(
      ByteData.sublistView(loud.bytes, 44).getInt16(200, Endian.little).abs(),
      greaterThan(ByteData.sublistView(w.bytes, 44).getInt16(200, Endian.little).abs()),
    );
    expect(
      [
        w.silent,
        Wav.parse(Uint8List.fromList([...w.bytes.take(44), ...List.filled(3202, 0)]))!.silent,
      ],
      [false, true],
    );
    for (final bad in [
      Uint8List(0),
      Uint8List(44),
      noise(500),
      Uint8List.fromList(w.bytes.sublist(0, 40)),
      Uint8List.fromList([...w.bytes]..[22] = 2),
    ]) {
      expect(Wav.parse(bad), isNull);
    }
  });

  test('a recording travels once, then only its id', () async {
    store = Store(temp(), {});
    final h = await hostOn(48131), g = GuestRoom(person('Guest'), hub(), h.code, dials: [dialTo(48131)]);
    expect(await g.join(), isTrue);
    await until(() => g.players.value.length == 2 && h.players.value.length == 2);

    final id = randomId(), heard = <(String, String)>[], sent = <String>[];
    store.soundFile(id)
      ..createSync(recursive: true)
      ..writeAsBytesSync(tone(10000));
    store.addSound(id, 'Mera wala');
    final keep = temp();
    // Both phones share one store here, so only the host's side answers and only the guest's side listens.
    final from = SoundPost(h, keep: temp()), to = SoundPost(g, keep: keep, onHeard: (p, n) => heard.add((p.name, n)));
    final sub = g.signals.listen((s) => sent.add('${s.$2['k']}'));

    SoundPost.send(h, 'rec-$id');
    await until(() => heard.length == 1, 'the recording arrives');
    expect(heard.single, ('Host', 'Mera wala'));
    expect(keep.listSync(recursive: true).whereType<File>().single.lengthSync(), 20044);
    expect(sent, ['snd', 'snddata']);

    await Future<void>.delayed(const Duration(milliseconds: 1100));
    SoundPost.send(h, 'rec-$id');
    await until(() => heard.length == 2, 'the second time');
    expect(sent, ['snd', 'snddata', 'snd'], reason: 'the audio is not sent again');

    // Nobody can push audio that was not asked for, or something that is no recording.
    h.signal('*', {'k': 'snddata', 's': 'rec-${randomId()}', 'b': base64Encode(tone(50))});
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    final bad = randomId();
    store.soundFile(bad).writeAsBytesSync(noise(400));
    store.addSound(bad, 'Bad');
    SoundPost.send(h, 'rec-$bad');
    await until(() => sent.length == 6);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(heard, hasLength(2));
    expect(keep.listSync(recursive: true).whereType<File>(), hasLength(1));

    // A tape for Rewind: fetched by its key, once.
    final key = from.keepTape(tone(128000)), tape = await to.tape(h.me.id, key);
    expect(tape!.lengthSync(), 256044);
    expect(await tape.readAsBytes(), tone(128000));
    final before = sent.length;
    expect((await to.tape(h.me.id, key))!.path, tape.path);
    expect(sent.length, before);

    store.dropSound(id);
    expect(store.soundFile(id).existsSync(), isFalse);
    await sub.cancel();
    from.close();
    to.close();
    await g.leave();
    await h.leave();
  });
}
