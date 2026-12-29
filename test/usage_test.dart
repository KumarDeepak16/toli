import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/core/app.dart';
import 'package:toli/core/usage.dart';
import 'package:toli/games/game.dart';
import 'package:toli/net/room.dart';
import 'package:toli/ui/hello.dart';

import 'stage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late HttpServer server;
  late List<Map<String, dynamic>> heard;
  Object? answer;
  var status = 200;

  setUp(() async {
    HttpOverrides.global = null;
    await openStore();
    heard = [];
    answer = {'ok': true, 'notes': <Object>[]};
    status = 200;
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((q) async {
      heard.add(jsonDecode(await utf8.decoder.bind(q).join()) as Map<String, dynamic>);
      q.response.statusCode = status;
      q.response.write(jsonEncode(answer));
      await q.response.close();
    });
    Usage.url = 'http://127.0.0.1:${server.port}/exec';
    Usage.letters.value = const [];
  });
  tearDown(() async {
    Usage.url = usageUrl;
    await server.close(force: true);
  });

  void allow([bool yes = true]) => store
    ..setFlag('usage on', yes)
    ..setFlag('usage told', true);

  test('nothing leaves the phone before the player was told, or after a no', () async {
    Usage.match('ludo', friends: true);
    await Usage.send();
    allow(false);
    await Usage.send();
    expect(heard, isEmpty);
    allow();
    await Usage.send();
    expect(heard.single['name'], 'Deepak');
    expect(heard.single['id'], isNot(contains(store.profile!.id)));
    expect(heard.single.keys, unorderedEquals(['id', 'name', 'country', 'android', 'version', 'days', 'got']));
  });

  test('a new phone says hello once, without a name, and never after an answer', () async {
    status = 500;
    await Usage.hello();
    status = 200;
    await Usage.hello();
    await Usage.hello();
    expect(heard, hasLength(2), reason: 'again only because the first one did not arrive');
    expect(heard.last.keys, unorderedEquals(['id', 'country', 'android', 'version', 'days']));
    expect('${heard.last}', isNot(contains('Deepak')));
    final id = heard.last['id'];
    allow();
    await Usage.send();
    expect(heard.last['id'], id, reason: 'still one person');
    await openStore();
    allow(false);
    heard.clear();
    await Usage.hello();
    expect(heard, isEmpty, reason: 'a no is a no');
  });

  test('a day adds up, waits while there is no answer, and goes once it is over and sent', () async {
    allow();
    final today = Usage.dayOf(DateTime.now());
    store.usage = {
      'days': {
        '2026-01-01': {'secs': 60},
      },
    };
    Usage.match('ludo', friends: true);
    Usage.match('ludo', friends: false);
    status = 500;
    await Usage.send();
    expect((store.usage['days'] as Map).keys, ['2026-01-01', today]);
    status = 200;
    await Usage.send();
    expect((heard.last['days'] as Map)[today], {
      'games': {'ludo': 2},
      'friends': 1,
    });
    expect((store.usage['days'] as Map).keys, [today]);
  });

  test('a message from the sheet shows once, with safe links only', () async {
    allow();
    answer = {
      'ok': true,
      'notes': [
        {'id': 'a', 'title': '', 'text': 'Rate us', 'link': 'https://toli.1619.in'},
        {'id': 'b', 'title': 'x', 'text': 'y', 'link': 'intent://bad'},
        {'id': 5},
      ],
    };
    await Usage.send();
    expect([for (final l in Usage.letters.value) '${l.id} ${l.link}'], ['a https://toli.1619.in', 'b null']);
    Usage.letters.value.toList().forEach(Usage.read);
    await Usage.send();
    expect(Usage.letters.value, isEmpty);
    expect(heard.last['got'], ['a', 'b']);
    expect(store.usage['got'], isEmpty);
  });

  test('feedback goes out even with counting off, and says when it did not arrive', () async {
    allow(false);
    expect(await Usage.feedback('idea', 'Team mode', 'a@b.in'), isTrue);
    expect(heard.single['feedback'], {'kind': 'idea', 'text': 'Team mode', 'email': 'a@b.in'});
    expect(heard.single.containsKey('days'), isFalse);
    answer = {'ok': false};
    expect(await Usage.feedback('idea', 'Again', ''), isFalse);
  });

  test('stars are asked for only from people who come back, and never after an answer', () {
    expect(Stars.due, isFalse);
    store.usage = {'visits': Stars.days};
    expect(Stars.due, isFalse, reason: 'no matches yet');
    final m = play('ttt', [store.profile!.id, 'b'], (m) => m.phase == Phase.matchEnd);
    for (var i = 0; i < Stars.matches; i++) {
      store.addMatch(MatchView(jsonDecode(jsonEncode(m.view(store.profile!.id, 0))) as Json), [store.profile!, friends.first], '1', store.profile!.id);
    }
    expect(Stars.due, isTrue);
    Stars.later();
    expect(Stars.due, isFalse);
    store.usage = {...store.usage, 'visits': Stars.days + Stars.again};
    expect(Stars.due, isTrue);
    Stars.done();
    expect(Stars.due, isFalse);
  });

  testWidgets('popups', (t) async {
    await t.runAsync(loadFonts);
    await shoot(t, '40-counting', () => const _Open(showCounting));
    await shoot(t, '43-feedback', () => const _Open(showFeedback));
    await shoot(t, '41-stars', () => const _Open(showStars), then: (t) => t.tap(find.bySemanticsLabel('5 of 5 stars')));
    await shoot(
      t,
      '42-letter',
      () => _Open(
        (c) => showLetter(c, (
          id: 'a',
          title: 'Naya game aa gaya',
          text: 'Tower ab friends ke saath. Khel ke batao kaisa laga!',
          link: Uri.parse('https://toli.1619.in'),
        )),
      ),
    );
  });
}

/// Opens one sheet on an empty screen.
class _Open extends StatefulWidget {
  const _Open(this.show);
  final Future<void> Function(BuildContext) show;
  @override
  State<_Open> createState() => _OpenState();
}

class _OpenState extends State<_Open> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.show(context));
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}
