import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/songs.dart';
import 'package:toli/games/game.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/tube.dart';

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

  const one = 'dQw4w9WgXcQ', two = 'kJQP7kiw5Fk', list = 'PLFgquLnL59alCl_2TQvOiD5Vgm1hCaGSI';

  test('the video or the playlist is found in what YouTube shares, and nothing else', () {
    for (final (text, id) in [
      ('https://youtu.be/$one?si=abc', one),
      ('https://www.youtube.com/watch?v=$one', one),
      ('https://m.youtube.com/watch?app=desktop&v=$one&t=5s', one),
      ('https://music.youtube.com/watch?v=$one&list=RDAMVM$one', one),
      ('https://youtube.com/shorts/$one?feature=share', one),
      ('Suno ye: https://youtu.be/$one mast hai', one),
      ('https://youtube.com/playlist?list=$list&si=x', list),
      ('https://www.youtube.com/watch?v=$one&list=$list&index=2', list),
      ('', null),
      (one, null),
      ('https://youtu.be/short', null),
      ('https://example.com/watch?v=$one', null),
      ('https://notyoutube.com/watch?v=$one', null),
      ('https://youtube.com/@someone', null),
    ]) {
      expect(Tube.idIn(text), id, reason: text);
    }
  });

  test('YouTube starts at once, a playlist opens when its turn comes, and files go in between', () async {
    final shown = <String>[];
    songs.tube = (s) => shown.add('${s.id} ${s.on}');
    songs.addTube(one);
    expect((songs.song.value!.on, shown.last), (true, '$one true'), reason: 'nothing to send first');
    songs.addTube(list);
    await add(['a.mp3']);
    songs.over();
    expect(songs.song.value!.id, list);
    songs.opened('another', [one]);
    expect(songs.song.value!.id, list);
    songs.opened(list, [two, 'broken', one]);
    expect((songs.song.value!.id, songs.song.value!.next.length, songs.song.value!.next.first.id), (two, 2, one));
    songs.over();
    songs.over();
    await settle();
    expect((songs.song.value!.tube, songs.song.value!.wait), (false, true));
    expect(player, contains('songopen'));
  });

  test('a playlist that is empty is skipped, and only the one who leads opens it', () {
    r.hear(asha.id, Song((id: list, ms: 0), on: true, at: 0).toJson());
    songs.opened(list, [one]);
    songs.byHand(false, 5000);
    expect((songs.song.value!.id, songs.song.value!.on), (list, true));
    songs.toggle();
    songs.opened(list, const []);
    expect(songs.song.value, isNull);
  });

  test('a pause on the video itself counts for all, and its length is learned', () {
    songs.addTube(one);
    songs.hears(one, 1000, 212000, on: true);
    expect(songs.length(songs.song.value!.track), 212000);
    songs.byHand(false, 7000);
    expect((r.sent.last['on'], r.sent.last['at']), (false, 7000));
  });

  test('a song shared before the room was open plays in the next one', () async {
    songs.close();
    Songs.shared = one;
    songs = Songs(r);
    await Future<void>.delayed(const Duration(milliseconds: 2100));
    expect((songs.song.value!.id, Songs.shared), (one, null));
  });

  test('nonsense from another phone is no song', () {
    final good = told('a' * 32, next: ['b' * 32]);
    expect(Song.parse(good)!.next.single.id, 'b' * 32);
    for (final bad in [
      {'id': '../x'},
      {'id': "x');alert(1)"},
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
