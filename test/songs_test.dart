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

  test('it starts when the last phone has the file, and a newcomer is told', () async {
    expect(await songs.start(picked, 'Tum Hi Ho.mp3'), isNull);
    await settle();
    final id = songs.song.value!.id;
    expect((songs.song.value!.wait, songs.meta!.name, r.files.file(id).readAsStringSync()), (true, 'Tum Hi Ho.m4a', 'small'));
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

  test('nobody waits for someone who left', () async {
    await songs.start(picked, 'a.mp3');
    r.hear(asha.id, {'k': 'songok', 'id': songs.song.value!.id});
    r.put(people: [asha]);
    expect(songs.song.value!.on, isTrue);
  });

  test('a slow phone joins in at the right place once the file is there', () async {
    final id = 'a' * 32;
    r.hear(asha.id, {'k': 'song', 'id': id, 'on': true, 'at': 5000, 'wait': false});
    await settle();
    expect(player.where((p) => p.startsWith('set')), isEmpty);
    await r.files.add(picked, FileMeta(id, 'x.m4a', 3, 'audio/mp4'));
    await settle();
    expect(player.last, 'set true');
    expect(songs.song.value!.now, greaterThan(5000), reason: 'the others went on meanwhile');
    expect(r.sent.last, {'k': 'songok', 'id': id});
    // The end on this phone is no end for the others: the one who started it says so.
    songs.over();
    expect(songs.song.value, isNotNull);
    songs.toggle();
    expect((songs.song.value!.on, r.sent.last['on']), (false, false));
    r.hear(asha.id, {'k': 'song'});
    await settle();
    expect((songs.song.value, player.last), (null, 'songend'));
  });

  test('nonsense from another phone is no song', () {
    for (final (id, at) in [('../x', 1), ('a' * 32, -1), ('a' * 32, 1 << 40), (5, 1)]) {
      expect(Song.parse({'id': id, 'on': true, 'at': at}), isNull);
    }
  });
}
