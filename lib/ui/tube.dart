import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:solar_icons/solar_icons.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../core/app.dart';
import '../core/songs.dart';
import '../net/tube.dart';
import 'about.dart';
import 'kit.dart';
import 'song.dart';
import 'theme.dart';

/// Open wide at the bottom, or small beside the dock.
final tubeWide = ValueNotifier(false);

/// The YouTube player, there only while a song from YouTube plays. It is small and round beside the
/// dock, where it can be moved out of the way, and grows into a sheet with everything about the
/// songs. It is one and the same player all the time, so the music never stops for it.
class TubePlayer extends StatefulWidget {
  const TubePlayer(this.songs, {super.key});
  final Songs songs;

  static const small = 54.0;

  @override
  State<TubePlayer> createState() => _TubePlayerState();
}

class _TubePlayerState extends State<TubePlayer> {
  late final Songs songs = widget.songs;

  /// YouTube does not allow it to play unseen, so it stops behind other apps and comes back in step.
  late final _life = AppLifecycleListener(onHide: () => _run('away()'), onShow: () => _run('back()').then((_) => songs.play()));
  WebViewController? _web;
  bool _ready = false, _broken = false;
  Offset? _spot;

  @override
  void initState() {
    super.initState();
    _life;
    songs.tube = _show;
    songs.song.addListener(_onSong);
    _onSong();
  }

  @override
  void dispose() {
    _life.dispose();
    songs.tube = null;
    songs.song.removeListener(_onSong);
    super.dispose();
  }

  Future<void> _run(String js) async {
    if (_ready) await _web?.runJavaScript(js);
  }

  void _onSong() {
    final on = songs.song.value?.tube ?? false;
    if (on && _web == null && !_broken) {
      _open();
    } else if (!on) {
      _web = null;
      _ready = _broken = false;
      tubeWide.value = false;
    }
    if (mounted) setState(() {});
  }

  void _show(Song s) => _run('show(${jsonEncode({'id': s.id, 'list': Tube.isList(s.id), 'on': s.on, 'at': s.now / 1000})})');

  Future<void> _open() async {
    // None in tests and on a computer.
    if (WebViewPlatform.instance == null) return;
    final web = _web = WebViewController();
    try {
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setBackgroundColor(Colors.black);
      await web.addJavaScriptChannel('Toli', onMessageReceived: (x) => mounted && identical(web, _web) ? _heard(x.message) : null);
      await web.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            if (!r.isMainFrame || r.url.startsWith(_home) || r.url.startsWith('about:')) return NavigationDecision.navigate;
            // Its title and logo lead to YouTube.
            if (r.url.startsWith('https://')) openLink(r.url);
            return NavigationDecision.prevent;
          },
        ),
      );
      if (web.platform case final AndroidWebViewController a) await a.setMediaPlaybackRequiresUserGesture(false);
      if (mounted && identical(web, _web)) await web.loadHtmlString(_page, baseUrl: _home);
    } catch (e) {
      debugPrint('tube: $e');
      if (mounted) setState(() => _broken = true);
    }
  }

  void _heard(String text) {
    final s = songs.song.value;
    final Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException {
      return;
    }
    if (s == null || j is! Map) return;
    // Late news about the one before.
    if (j['k'] != 'ready' && j['id'] != s.id) return;
    int ms(Object? v) => v is num && v.isFinite && v > 0 ? (v * 1000).round() : 0;
    switch (j['k']) {
      case 'ready':
        _ready = true;
        songs.play();
      case 'at':
        songs.hears(s.id, ms(j['at']), ms(j['long']), on: j['on'] == true);
      case 'hand':
        songs.byHand(j['on'] == true, ms(j['at']));
      case 'end':
        songs.over();
      case 'list' when j['ids'] is List:
        songs.opened(s.id, (j['ids'] as List).whereType<String>().toList());
      case 'bad':
        toast(
          Tube.isList(s.id) ? 'That playlist could not be opened. It may be private' : 'YouTube does not let this one play here',
          icon: SolarIconsOutline.dangerCircle,
          color: C.coral,
        );
        songs.over();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = songs.song.value, web = _web;
    if (s == null || !s.tube) return const SizedBox();
    final video = web == null || _broken
        ? ColoredBox(
            color: Colors.black,
            child: Center(
              child: Text(
                _broken ? 'This phone needs a newer Android System WebView' : '',
                textAlign: TextAlign.center,
                style: T.body(14, color: C.paper),
              ),
            ),
          )
        : WebViewWidget(key: ObjectKey(web), controller: web);
    return LayoutBuilder(
      builder: (context, box) {
        final pad = MediaQuery.paddingOf(context), w = min(box.maxWidth, 560.0), left = (box.maxWidth - w) / 2;
        // YouTube wants at least 200 each way.
        final size = Size(w - 32, max(200, (w - 32) * 9 / 16));
        final high = min(box.maxHeight - pad.top - 20, size.height + 470 + pad.bottom), top = box.maxHeight - high;
        const d = TubePlayer.small;
        Offset inside(Offset o) => Offset(o.dx.clamp(0, box.maxWidth - d), o.dy.clamp(pad.top, max(pad.top, box.maxHeight - d - pad.bottom)));
        // Beside the dock, or above it where the screen is too narrow for both.
        final spot = inside(_spot ?? Offset(box.maxWidth - d - 6, box.maxHeight - pad.bottom - (box.maxWidth < 360 ? 146 : 77)));
        return ValueListenableBuilder(
          valueListenable: tubeWide,
          builder: (_, wide, _) => TweenAnimationBuilder<double>(
            tween: Tween(end: wide ? 1 : 0),
            duration: Calm.on.value ? Duration.zero : const Duration(milliseconds: 340),
            curve: const Cubic(.32, .72, 0, 1),
            builder: (_, t, _) => Stack(
              children: [
                if (t > 0) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: () => tubeWide.value = false,
                      child: ColoredBox(color: const Color(0xFF101014).withValues(alpha: .45 * t)),
                    ),
                  ),
                  Positioned(
                    left: left,
                    width: w,
                    top: top + high * (1 - t),
                    height: high,
                    child: Material(
                      color: C.paper,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
                      child: Column(
                        children: [
                          // Pulled down, it goes back beside the dock.
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) > 0 ? tubeWide.value = false : null,
                            onTap: () => tubeWide.value = false,
                            child: Semantics(
                              button: true,
                              label: 'Make the player small',
                              child: SizedBox(
                                height: 28,
                                width: double.infinity,
                                child: Center(
                                  child: Container(
                                    width: 38,
                                    height: 5,
                                    decoration: BoxDecoration(color: C.line, borderRadius: BorderRadius.circular(3)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: size.height),
                          Expanded(
                            child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + pad.bottom), child: SongList(songs)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                // Known by its key: what comes and goes around it must never make the player anew, which stops it.
                Positioned.fromRect(
                  key: const ValueKey('video'),
                  rect: Rect.lerp(spot & const Size.square(d), Offset(left + 16, top + 28 + high * (1 - t)) & size, t)!,
                  child: Container(
                    decoration: BoxDecoration(
                      color: C.paper,
                      borderRadius: BorderRadius.circular(d / 2 - 9 * t),
                      boxShadow: const [BoxShadow(color: Color(0x332A2550), blurRadius: 16, offset: Offset(0, 5))],
                    ),
                    padding: EdgeInsets.all(3 * (1 - t)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(d / 2 - 9 * t),
                      child: IgnorePointer(
                        ignoring: !wide,
                        child: FittedBox(
                          fit: BoxFit.cover,
                          clipBehavior: Clip.hardEdge,
                          child: SizedBox.fromSize(size: size, child: video),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!wide)
                  Positioned.fromRect(
                    rect: spot & const Size.square(d),
                    child: Semantics(
                      button: true,
                      label: 'The song everyone hears',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => tubeWide.value = true,
                        onPanUpdate: (d) => setState(() => _spot = inside((_spot ?? spot) + d.delta)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// YouTube wants to know which app shows its player, by an address made from the app's id.
const _home = 'https://in.dev1619.toli';

const _page =
    '''
<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body,#p{margin:0;width:100%;height:100%;background:#000;overflow:hidden}</style>
<div id="p"></div>
<script>
var p, id = '', list = false, want = false, held = false, gone = false, slow = 0, hand = 0;
function post(m) { m.id = id; Toli.postMessage(JSON.stringify(m)); }
function tell() { if (id && !list) post({ k: 'at', at: p.getCurrentTime(), long: p.getDuration(), on: p.getPlayerState() === 1 }); }
function onYouTubeIframeAPIReady() {
  p = new YT.Player('p', {
    width: '100%', height: '100%', playerVars: { playsinline: 1, rel: 0, controls: 0, disablekb: 1, fs: 0, iv_load_policy: 3, origin: '$_home' },
    events: {
      onReady: function () { post({ k: 'ready' }); setInterval(tell, 1000); },
      onStateChange: function (e) {
        var s = e.data;
        if (list) {
          var ids = p.getPlaylist();
          if (ids && ids.length) { clearTimeout(slow); list = false; post({ k: 'list', ids: ids.slice(0, 50) }); }
          return;
        }
        if (s === 0) return post({ k: 'end' });
        tell();
        if (gone || s !== 1 && s !== 2) return;
        clearTimeout(hand);
        held = false;
        if (want === (s === 1)) return;
        // By hand here, unless Android stopped it because Toli is just going behind another app.
        hand = setTimeout(function () {
          if (gone || document.hidden || p.getPlayerState() !== s) return;
          // It stays so, whatever the others hear.
          held = s === 2;
          post({ k: 'hand', on: s === 1, at: p.getCurrentTime() });
        }, 600);
      },
      onError: function () { clearTimeout(slow); post({ k: 'bad' }); }
    }
  });
}
function show(s) {
  if (s.id !== id) {
    id = s.id; list = s.list; want = s.on; held = false;
    clearTimeout(slow);
    if (list) {
      slow = setTimeout(function () { post({ k: 'bad' }); }, 12000);
      return p.cuePlaylist({ list: id, listType: 'playlist' });
    }
    return want && !gone ? p.loadVideoById(id, s.at) : p.cueVideoById(id, s.at);
  }
  if (list) return;
  if (s.on !== want) held = false;
  want = s.on;
  if (gone) return;
  if (Math.abs(p.getCurrentTime() - s.at) > 1.5) p.seekTo(s.at + (want ? .4 : 0), true);
  if (held) return;
  if (want) p.playVideo(); else p.pauseVideo();
}
function away() { gone = true; p.pauseVideo(); }
function back() { gone = false; }
</script>
<script src="https://www.youtube.com/iframe_api"></script>
''';
