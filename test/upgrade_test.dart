import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:toli/core/app.dart';
import 'package:toli/core/store.dart';
import 'package:toli/games/game.dart';
import 'package:toli/net/files.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/home.dart';

import 'stage.dart';

/// What versions before this one left on a phone. Every new version has to open it.
Map<String, dynamic> _saved({required bool v130}) {
  final now = DateTime.now().millisecondsSinceEpoch, me = 'a' * 32, asha = 'b' * 32;
  Map<String, dynamic> p(String id, String name, int wins) => {
    'id': id, 'name': name, 'look': [10, 3, 0, 1, 0], 'on': true, 'played': 3, 'won': 1, 'score': 40, 'wins': wins, //
  };
  final kinds = ['ulta', '2048', 'hexgl', 'maze', 'guess', 'ludo', 'doodle', 'bingo', 'ttt', 'rps', 'tower', 'a game from later'];
  return {
    'me': {
      'id': me,
      'name': 'Deepak',
      'look': [10, 3, 0, 1, 0],
      'on': true,
      'played': 0,
      'won': 0,
      'score': 0,
    },
    'score': 340, 'played': kinds.length, 'won': 4, //
    'history': [
      for (final (i, k) in kinds.indexed)
        {
          'kind': k, 'at': now - i * 3600000, 'bestOf': 3, 'log': '$i', 'champs': i < 4 ? [me] : (i < 6 ? <String>[] : [asha]), //
          'players': [p(me, 'Deepak', 2), p(asha, 'Asha', 1)],
        },
      // Damaged, or from who knows where.
      {'kind': 'ludo'},
      null,
    ],
    'rooms': [
      for (final (i, c) in ['K7M29QXA', 'B4C5D6E7', 'ZZ22YY33'].indexed)
        {
          'code': c,
          'log': '$i',
          'at': now - i,
          'people': [p(asha, 'Asha', 0)],
          'last': 'hi',
        },
    ],
    'room': {'code': 'K7M29QXA', 'token': 't', 'at': now},
    'seats': {'K7M29QXA': 't'},
    'guise': {'no': '5', 'at': 'x'},
    'pins': ['my-win-gone'], 'sounds': [1, 'x'], 'usage': {'ok': true, 'id': 'u'}, //
    'looks': [
      [1, 2, 3, 4, 5],
      'x',
    ],
    if (v130) ...{
      'best': {'tower': 90, 'sort0': 61000},
      'number': '7077417589',
      'friends': [p(asha, 'Asha', 0)..['no'] = '8649965059', null],
    },
  };
}

void main() {
  setUpAll(loadFonts);
  test('of 200 old matches the totals stay, and only what is still shown stays on disk', () async {
    final dir = Directory.systemTemp.createTempSync('toli_many_'), temp = Directory.systemTemp.createTempSync('toli_temp_');
    final old = _saved(v130: true), one = (old['history'] as List).first as Map;
    old['history'] = [
      for (var i = 0; i < 200; i++)
        {
          ...one,
          'kind': i.isEven ? 'ludo' : 'tower',
          'log': 'm$i',
          'at': 1000000 - i,
          'champs': i < 30 ? one['champs'] : ['b' * 32],
        },
    ];
    old['played'] = 230;
    File('${dir.path}/toli.json').writeAsStringSync(jsonEncode(old));
    final photo = 'c' * 32, lost = 'd' * 32;
    final song = '9' * 32;
    for (final (log, file) in [('m3', photo), ('m150', lost), ('0', song)]) {
      File('${dir.path}/chats/$log.jsonl')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          '${jsonEncode({
            ...ChatMsg('e' * 32, 'b' * 32, 'file', FileMeta(file, 'a', 5, file == song ? songMime : 'image/jpeg', 2, 2).toJson(), at: 1, seq: 1).toJson(),
            'name': 'Asha',
            'look': [10, 3, 0, 1, 0],
          })}\n',
        );
    }
    for (final f in [photo, lost, '$lost.part', song]) {
      File('${dir.path}/files/$f')
        ..createSync(recursive: true)
        ..writeAsStringSync('12345');
    }
    File('${dir.path}/sounds/${'f' * 32}.wav')
      ..createSync(recursive: true)
      ..writeAsStringSync('mine');
    for (final f in ['toli-story.png', 'file_picker/x', 'update/toli.apk', 'WebView/x']) {
      File('${temp.path}/$f').createSync(recursive: true);
    }
    final s = (await Store.open(dir))..oneRoom();
    await s.sweep(temp);
    expect((s.history.length, s.profile!.played), (Store.maxMatches, 230));
    final t = s.tally;
    expect((t.games['ludo']!.played, t.games['tower']!.won, t.streak, t.best), (100, 15, 30, 30));
    expect(t.games['ludo']!.last.millisecondsSinceEpoch, 1000000);
    expect((t.rival!.$1, t.rival!.$2.name), (200, 'Asha'));
    List<String> names(String d) => [for (final f in Directory(d).listSync()) f.uri.pathSegments.lastWhere((x) => x.isNotEmpty)]..sort();
    expect(names('${dir.path}/chats'), ['0.jsonl', 'm3.jsonl'], reason: 'the room of this phone and a match still listed');
    expect(names('${dir.path}/files'), [photo]);
    expect(names('${dir.path}/sounds'), hasLength(1));
    expect(names(temp.path), ['WebView', 'update']);
  });
  for (final v130 in [false, true]) {
    testWidgets('data of ${v130 ? '1.3.0' : '1.2.0'} opens, with nothing lost and nothing broken', (t) async {
      final dir = Directory.systemTemp.createTempSync('toli_old_');
      File('${dir.path}/toli.json').writeAsStringSync(jsonEncode(_saved(v130: v130)));
      await t.runAsync(() async {
        store = await Store.open(dir)
          ..oneRoom();
        expect(store.number, matches(r'^[1-9]\d{9}$'));
        expect(store.guise.no, isNot(store.number));
        await store.flush();
        // A second start changes nothing more.
        final again = await Store.open(dir);
        expect(again.guise, store.guise, reason: 'the same face under Online after a restart');
        expect((again.profile!.tied, again.history.length, again.number), (2, 12, store.number));
      });
      final me = store.profile!;
      expect((me.name, me.played, me.won, me.tied, me.score), ('Deepak', 12, 4, 2, 340));
      expect((store.history.length, store.rooms.single.code), (12, 'K7M29QXA'));
      expect(store.friends.length, v130 ? 1 : 0);
      expect(store.best('tower'), v130 ? 90 : null);
      expect(store.looks, isEmpty);
      expect(me.look, [10, 3, 0, 1, 0]);
      final names = [for (final m in store.history) nameOfGame(m.kind)];
      expect(names.take(5), ['Rewind', '2048', 'HexGL', 'Maze', 'Guess the Number']);
      expect(names.last, 'Old game');
      for (final icon in [SolarIconsOutline.chart, SolarIconsOutline.settings]) {
        await shoot(
          t,
          'upgrade',
          () => const Home(),
          on: ['phone'],
          then: (t) async {
            await t.tap(find.byIcon(icon));
            await t.pump(const Duration(seconds: 1));
            // Every row gets built, down to the last one.
            for (var i = 0; i < 8; i++) {
              await t.drag(find.byType(Home), const Offset(0, -500));
              await t.pump(const Duration(milliseconds: 300));
              expect(t.takeException(), isNull);
            }
          },
        );
      }
    });
  }
}
