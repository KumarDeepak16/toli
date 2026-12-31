import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/songs.dart';
import 'package:toli/games/game.dart';
import 'package:toli/net/files.dart';

import 'stage.dart';

/// A room whose notes are caught instead of sent.
class _Wire extends StageHost {
  _Wire(super.me, super.files);
  final sent = <Json>[];
  final _in = StreamController<(String, Json)>.broadcast(sync: true);
  @override
  Stream<(String, Json)> get signals => _in.stream;
  @override
  void signal(String to, Json d) => sent.add(d);
  void hear(String from, Json d) => _in.add((from, d));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final asha = friends[0], kabir = friends[1];
  final player = <String>[];
  late _Wire r;
  late Songs songs;
  late File picked;

  setUp(() {
    player.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('toli/device'), (c) async {
      player.add(c.method == 'songset' ? 'set ${(c.arguments as Map)['on']}' : c.method);
      if (c.method != 'songshrink') return null;
      File((c.arguments as Map)['to'] as String).writeAsStringSync('small');
      return 180000;
    });
    final dir = Directory.systemTemp.createTempSync('toli_songs_');
    picked = File('${dir.path}/x.mp3')..writeAsStringSync('big');
    r = _Wire(friends[2], FileHub(Directory('${dir.path}/files')))..put(people: [asha, kabir]);
    songs = Songs(r);
  });
  tearDown(() => songs.close());

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

  Future<String?> add(List<String> names) => songs.add([for (final n in names) (file: picked, name: n)]);
  Json told(String id, {bool on = true, int at = 0, List<String> next = const []}) =>
      Song((id: id, ms: 180000), on: on, at: at, next: [for (final n in next) (id: n, ms: 1000)]).toJson();

  test('it starts when the last phone has the file, and a newcomer is told', () async {
    expect(await add(['Tum Hi Ho.mp3']), isNull);
    await settle();
    final id = songs.song.value!.id;
    expect((songs.song.value!.wait, songs.about(id).name, r.files.file(id).readAsStringSync()), (true, 'Tum Hi Ho', 'small'));
    r.hear(asha.id, {'k': 'songok', 'id': 'another'});
    r.hear(asha.id, {'k': 'songok', 'id': id});
    expect(songs.song.value!.on, isFalse, reason: 'Kabir is on a slow line');
    r.hear(kabir.id, {'k': 'songok', 'id': id});
    await settle();
    expect((songs.song.value!.on, player.last), (true, 'set true'));
    r.sent.clear();
    r.put(people: [asha, kabir, friends[3]]);
    expect((r.sent.single['id'], r.sent.single['on']), (id, true));
  });

  test('a list plays on by itself, waits for each song, and ends', () async {
    expect(await add(['a.mp3', 'b.mp3', 'c.mp3']), isNull);
    final [b, c] = songs.song.value!.next;
    for (final p in [asha, kabir]) {
      r.hear(p.id, {'k': 'songok', 'id': songs.song.value!.id});
      r.hear(p.id, {'k': 'songok', 'id': b.id});
    }
    expect((songs.song.value!.on, songs.about(b.id).name), (true, 'b'));
    songs.over();
    expect((songs.song.value!.id, songs.song.value!.on), (b.id, true), reason: 'everyone had it already');
    songs.over();
    expect((songs.song.value!.id, songs.song.value!.wait), (c.id, true), reason: 'this one is still on its way');
    songs.toggle();
    expect((songs.song.value!.on, songs.song.value!.wait), (true, false), reason: 'by hand it starts at once');
    songs.over();
    expect(songs.song.value, isNull);
  });

  test('a phone that never answers is waited for once', () async {
    songs.close();
    songs = Songs(r, patience: const Duration(milliseconds: 150));
    await add(['a.mp3', 'b.mp3']);
    r.hear(asha.id, {'k': 'songok', 'id': songs.song.value!.id});
    expect(songs.song.value!.wait, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(songs.song.value!.on, isTrue);
    final next = songs.song.value!.next.single.id;
    r.hear(asha.id, {'k': 'songok', 'id': next});
    songs.skip();
    expect((songs.song.value!.id, songs.song.value!.on), (next, true));
  });

  test('nobody waits for someone who left, and the list outlives the one who made it', () async {
    await add(['a.mp3']);
    r.hear(asha.id, {'k': 'songok', 'id': songs.song.value!.id});
    r.put(people: [asha]);
    expect(songs.song.value!.on, isTrue);
    r.hear(kabir.id, told('a' * 32, next: ['b' * 32]));
    r.sent.clear();
    r.put(people: []);
    songs.over();
    expect(songs.song.value!.id, 'b' * 32, reason: 'Kabir, who led, is gone');
  });

  test('a slow phone joins in at the right place once the file is there', () async {
    final id = 'a' * 32;
    r.hear(asha.id, told(id, at: 5000));
    await settle();
    expect(player.where((p) => p.startsWith('set')), isEmpty);
    await r.files.add(picked, FileMeta(id, 'x.m4a', 3, 'audio/mp4'));
    await settle();
    expect(player.last, 'set true');
    expect(songs.song.value!.now, greaterThan(5000), reason: 'the others went on meanwhile');
    expect(r.sent.last, {'k': 'songok', 'id': id});
    // The end on this phone is no end for the others: the one who leads says so.
    songs.over();
    expect(songs.song.value, isNotNull);
    songs.toggle();
    expect((songs.song.value!.on, r.sent.last['on']), (false, false));
    r.hear(asha.id, {'k': 'song'});
    await settle();
    expect((songs.song.value, player.last), (null, 'songend'));
  });

  test('nonsense from another phone is no song', () {
    final good = told('a' * 32, next: ['b' * 32]);
    expect(Song.parse(good)!.next.single.id, 'b' * 32);
    for (final bad in [
      {'id': '../x'},
      {'id': 5},
      {'ms': 0},
      {'at': -1},
      {'at': 1 << 40},
      {'on': 'yes'},
    ]) {
      expect(Song.parse({...good, ...bad}), isNull, reason: '$bad');
    }
    expect(
      Song.parse({
        ...good,
        'next': [
          1,
          ['../x', 1],
          ['b' * 32],
        ],
      })!.next,
      isEmpty,
    );
  });
}
