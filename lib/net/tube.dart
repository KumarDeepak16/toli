import 'dart:convert';
import 'dart:io';

/// Songs from YouTube. Only the number of a video or a playlist travels between the phones;
/// each phone plays it from YouTube itself.
abstract final class Tube {
  static final _video = RegExp(r'^[\w-]{11}$'), _list = RegExp(r'^(PL|OLAK5uy_)[\w-]{10,60}$');

  static bool isVideo(String id) => _video.hasMatch(id);
  static bool isList(String id) => _list.hasMatch(id);
  static bool has(String id) => isVideo(id) || isList(id);

  static final _link = RegExp(r'https?://(?:[\w-]+\.)?(?:youtube\.com|youtu\.be)/[^\s<>"]+');

  /// The playlist or video in a copied or shared text. Null when there is none.
  static String? idIn(String text) {
    for (final m in _link.allMatches(text)) {
      final u = Uri.tryParse(m[0]!);
      if (u == null) continue;
      final p = u.pathSegments;
      final id = switch (p) {
        [final v] when u.host.endsWith('youtu.be') => v,
        ['shorts' || 'live' || 'embed', final v, ...] => v,
        _ => u.queryParameters['v'],
      };
      if (u.queryParameters['list'] case final l? when isList(l)) return l;
      if (id != null && isVideo(id)) return id;
    }
    return null;
  }

  static String page(String id) => 'https://www.youtube.com/${isList(id) ? 'playlist?list=' : 'watch?v='}$id';
  static String picture(String id) => 'https://i.ytimg.com/vi/$id/mqdefault.jpg';

  /// What YouTube calls it. Null when it does not say.
  static Future<String?> title(String id) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final q = await http.getUrl(Uri.https('www.youtube.com', '/oembed', {'format': 'json', 'url': page(id)}));
      final r = await q.close().timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(await r.transform(utf8.decoder).join().timeout(const Duration(seconds: 8)));
      final t = j is Map ? j['title'] : null;
      return t is String && t.trim().isNotEmpty ? t.trim() : null;
    } on Exception {
      return null;
    } finally {
      http.close(force: true);
    }
  }
}
