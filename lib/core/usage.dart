import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../games/game.dart';
import '../net/code.dart';
import 'app.dart';

/// The web app of tool/usage/Code.gs, ends in /exec. Not in the repo: it comes from env.json, with
/// --dart-define-from-file=env.json. Without it nothing is ever sent.
const usageUrl = String.fromEnvironment('TOLI_USAGE');

/// A message written in the sheet.
typedef Letter = ({String id, String title, String text, Uri? link});

/// How much Toli is used: minutes, opens and matches of each day, with the name and the country.
/// Before the player says yes only [hello] goes out, once and without the name. Nothing after a no.
/// A day is sent as what it adds up to so far, so sending it twice is no harm.
abstract final class Usage {
  /// Another one in tests.
  static String url = usageUrl;

  static const _beatEvery = Duration(minutes: 5);
  static final _watch = Stopwatch();
  static Timer? _beat;
  static DateTime? _left;
  static bool _busy = false;

  /// Not shown yet, oldest first.
  static final ValueNotifier<List<Letter>> letters = ValueNotifier(const []);

  static bool get told => store.flag('usage told', or: false);
  static bool get on => url.isNotEmpty && told && store.flag('usage on');

  static void start() {
    AppLifecycleListener(onShow: _open, onHide: _close);
    _open();
  }

  static void _open() {
    // Back from the photo picker is not a new visit.
    if (_left == null || DateTime.now().difference(_left!) > const Duration(minutes: 1)) _edit((d) => d['opens'] = _of(d, 'opens') + 1);
    _watch
      ..reset()
      ..start();
    _beat ??= Timer.periodic(_beatEvery, (_) => send());
    unawaited(send());
  }

  static void _close() {
    _left = DateTime.now();
    _tally();
    _watch.stop();
    _beat?.cancel();
    _beat = null;
    unawaited(send());
  }

  static void match(String kind, {required bool friends}) => _edit((d) {
    final games = d['games'] = {...?(d['games'] as Map?)};
    games[kind] = _of(games, kind) + 1;
    if (friends) d['friends'] = _of(d, 'friends') + 1;
  });

  static int _of(Map<dynamic, dynamic> m, String k) => intOf(m[k]) ?? 0;

  static String dayOf(DateTime t) => t.toIso8601String().substring(0, 10);

  static void _tally() {
    final secs = _watch.elapsed.inSeconds;
    if (secs == 0) return;
    _watch.reset();
    _edit((d) => d['secs'] = _of(d, 'secs') + secs);
  }

  static void _edit(void Function(Json day) change) {
    final u = store.usage, days = {...?(u['days'] as Map?)}, today = dayOf(DateTime.now());
    final day = <String, dynamic>{...?(days[today] as Map?)};
    if (day.isEmpty) u['visits'] = _of(u, 'visits') + 1;
    change(day);
    days[today] = day;
    // Two weeks without internet are kept, no more.
    final keep = days.keys.cast<String>().toList()..sort();
    u['days'] = {for (final k in keep.skip(keep.length > 14 ? keep.length - 14 : 0)) k: days[k]};
    store.usage = u;
  }

  /// Different days on which Toli was opened.
  static int get visits => _of(store.usage, 'visits');

  static Future<Json> _who() async {
    var u = store.usage;
    // Made for this alone, so it says nothing about rooms.
    if (u['id'] is! String) store.usage = u = {...u, 'id': 'u${randomId()}'};
    final phone = await Device.call<Map<Object?, Object?>>('about');
    final model = '${phone?['android'] ?? ''} ${phone?['model'] ?? ''}'.trim();
    return {'id': u['id'], 'name': store.profile?.name, 'country': phone?['country'], 'android': model, 'version': appVersion};
  }

  /// One new phone: its country, its model and Android version, and a random id. No name, no games.
  /// The player reads about it on the first screen and again in [showCounting].
  static Future<void> hello() async {
    if (url.isEmpty || told || store.profile == null || store.usage['hello'] == true || _busy) return;
    _busy = true;
    try {
      final who = await _who()
        ..remove('name');
      final today = {
        dayOf(DateTime.now()): {'opens': 1},
      };
      if (await _post({...who, 'days': today}) != null) store.usage = {...store.usage, 'hello': true};
    } catch (e) {
      // No internet. Tried again at the next start.
      debugPrint('hello: $e');
    } finally {
      _busy = false;
    }
  }

  static Future<void> send() async {
    _tally();
    if (!on || _busy || store.profile == null) return;
    _busy = true;
    try {
      final days = {...?(store.usage['days'] as Map?)}, got = [...?(store.usage['got'] as List?)];
      final j = await _post({...await _who(), 'days': days, 'got': got});
      if (j == null) return;
      final u = store.usage, today = dayOf(DateTime.now());
      // Matches played while this was on its way stay for the next time.
      u['days'] = {...?(u['days'] as Map?)}..removeWhere((k, v) => k != today && days.containsKey(k));
      u['got'] = [...?(u['got'] as List?)]..removeWhere(got.contains);
      store.usage = u;
      _read(j['notes']);
    } catch (e) {
      // No internet. The days wait in the store.
      debugPrint('usage: $e');
    } finally {
      _busy = false;
    }
  }

  static void _read(Object? notes) {
    if (notes is! List) return;
    final seen = store.usage['seen'] as List? ?? const [], now = [...letters.value];
    for (final n in notes) {
      if (n case {'id': final String id, 'title': final String title, 'text': final String text, 'link': final String link}) {
        if (id.isEmpty || text.isEmpty || seen.contains(id) || now.any((x) => x.id == id)) continue;
        final to = Uri.tryParse(link);
        now.add((id: id, title: title, text: text, link: to != null && to.scheme == 'https' && to.host.isNotEmpty ? to : null));
      }
    }
    if (now.length != letters.value.length) letters.value = now;
  }

  /// Each message is shown once.
  static void read(Letter l) {
    final u = store.usage;
    u['seen'] = [l.id, ...?(u['seen'] as List?)].take(60).toList();
    u['got'] = [...?(u['got'] as List?), l.id];
    store.usage = u;
    letters.value = [
      for (final x in letters.value)
        if (x.id != l.id) x,
    ];
  }

  /// Sent because the player pressed Send, so it does not need [on]. [kind] is idea, problem or nice.
  static Future<bool> feedback(String kind, String text, String email) async {
    try {
      return await _post({
            ...await _who(),
            'feedback': {'kind': kind, 'text': text, 'email': email},
          }) !=
          null;
    } catch (_) {
      return false;
    }
  }

  /// Like [feedback].
  static Future<bool> rate(int stars, String text, String email) async {
    try {
      return await _post({
            ...await _who(),
            'rate': {'stars': stars, 'text': text, 'email': email},
          }) !=
          null;
    } catch (_) {
      return false;
    }
  }

  static Future<Json?> _post(Json body) async {
    final http = HttpClient()
      ..userAgent = 'toli'
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final bytes = utf8.encode(jsonEncode(body));
      final q = await http.postUrl(Uri.parse(url))
        ..followRedirects = false
        ..headers.contentType = ContentType.json
        ..contentLength = bytes.length
        ..add(bytes);
      var r = await q.close().timeout(const Duration(seconds: 25));
      // Google runs the script first, then sends the answer from another address.
      if (r.statusCode == 302) {
        final to = Uri.tryParse(r.headers.value('location') ?? '');
        await r.drain<void>();
        if (to == null || to.scheme != 'https' || to.host != 'script.googleusercontent.com') return null;
        r = await (await http.getUrl(to)).close().timeout(const Duration(seconds: 25));
      }
      if (r.statusCode != 200) return null;
      final j = jsonDecode(await r.transform(utf8.decoder).join().timeout(const Duration(seconds: 25)));
      return j is Json && j['ok'] == true ? j : null;
    } finally {
      http.close(force: true);
    }
  }
}
