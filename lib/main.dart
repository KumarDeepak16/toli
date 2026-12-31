import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:solar_icons/solar_icons.dart';

import 'core/app.dart';
import 'core/songs.dart';
import 'core/store.dart';
import 'core/usage.dart';
import 'net/bell.dart';
import 'net/code.dart';
import 'net/room.dart';
import 'net/tube.dart';
import 'ui/call.dart';
import 'ui/home.dart';
import 'ui/buddy.dart';
import 'ui/invite.dart';
import 'ui/join.dart';
import 'ui/kit.dart';
import 'ui/splash.dart';
import 'ui/theme.dart';

final navigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Photos in chat may use this much memory before old ones are let go.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 48 << 20;
  store = (await Store.open())..oneRoom();
  try {
    await store.sweep(await getTemporaryDirectory());
  } catch (e) {
    // What could not go now goes on the next start.
    debugPrint('sweep: $e');
  }
  await Calm.init();
  Sound.init();
  unawaited(Art.forLooks([?store.profile?.look]));
  // The games by others keep their own licences, shown with all the rest in About.
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in const [('Tower Game', 'tower/LICENSE')]) {
      yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString('assets/arcade/$file'));
    }
  });
  runApp(const ToliApp());
  Usage.start();
}

class ToliApp extends StatefulWidget {
  const ToliApp({super.key});
  @override
  State<ToliApp> createState() => _ToliAppState();
}

class _ToliAppState extends State<ToliApp> {
  StreamSubscription<Uri>? _links;

  @override
  void initState() {
    super.initState();
    Reach.knocks.addListener(_onKnock);
    Reach.ping.addListener(_onPing);
    Reach.met.addListener(_onMet);
    Reach.start();
    currentRoom.addListener(_onRoom);
    Device.listen((call) async {
      switch (call.method) {
        case 'power':
          Calm.device(call.arguments == true);
        case 'songover':
          Songs.now?.over();
        case 'songback':
          Songs.now?.play();
        case 'quiet':
          Reach.quiet();
        case 'away':
          await _wentAway();
      }
    });
    _links = AppLinks().uriLinkStream.listen((uri) {
      if (uri.scheme == 'toli' && uri.host == 'song') return _onSong(uri.queryParameters['text'] ?? '');
      if (parseTag('$uri') case final friend?) {
        _tagged = friend;
        WidgetsBinding.instance.addPostFrameCallback((_) => _openTag());
        return;
      }
      final code = parseCode(uri.toString());
      if (code == null) return;
      invited.value = code;
      WidgetsBinding.instance.addPostFrameCallback((_) => openInvite());
    });
  }

  /// Shared to Toli from YouTube.
  void _onSong(String text) {
    final id = Tube.idIn(text);
    if (id == null) return toast('Only links from YouTube can play here', icon: SolarIconsOutline.infoCircle);
    if (Songs.now case final songs?) {
      final first = songs.song.value == null;
      songs.addTube(id);
      return toast(first ? 'It plays for everyone now' : 'It is in the list, and plays when its turn comes', icon: SolarIconsBold.headphonesRound);
    }
    Songs.shared = id;
    toast('Open or join a room, and it plays there', icon: SolarIconsBold.headphonesRound);
  }

  /// Closed from the notification, or after hours in the background.
  Future<void> _wentAway() async {
    final hosted = currentRoom.value?.isHost ?? false;
    // The screens first: a room that is gone has nothing left to show.
    navigator.currentState?.popUntil((r) => r.isFirst);
    await exitRoom();
    toast(hosted ? 'Open it again any time, with the same code' : 'Join again with the same code', title: hosted ? 'Your room is closed' : 'You left the room');
  }

  void _onKnock() {
    if (!splashDone || currentRoom.value != null) return;
    final now = DateTime.now();
    if (now.difference(_knocked) < const Duration(seconds: 12)) return;
    _knocked = now;
    Sound.play('receive');
    if (!Device.inFront) Device.notify('Someone is at your door', 'Tap to open your room');
    toast('Someone is at your door', title: 'Knock knock', look: store.profile?.look, yes: 'Open', no: 'No', onAnswer: _open);
  }

  void _open(bool yes) => yes ? openMyRoom?.call() : null;

  /// In a room now: a knock or a call from before is answered or out of date.
  void _onRoom() {
    if (currentRoom.value == null) return;
    _hangUp();
    toastKey.currentState?.drop(_open);
  }

  DateTime _knocked = DateTime(0);

  void _onMet() {
    final p = Reach.met.value;
    if (p == null) return;
    Sound.play('receive');
    toast('added you. You can ping each other now', title: p.name, look: p.look);
  }

  Future<void> _onPing() async {
    final p = Reach.ping.value;
    if (p == null || currentRoom.value?.code == p.code) return;
    _hangUp();
    final call = ++_calls;
    // Called while Toli opens: the start page comes first.
    while (!splashDone) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (!mounted || call != _calls) return;
    }
    Sound.play('receive');
    Buzz.solid();
    if (!Device.inFront) Device.notify('${p.from.name} wants you in', 'Tap to join the room', facePicture(p.from.look));
    _rings = Timer(callLasts, () => _missed(p));
    // In the middle of a game it stays small.
    final context = navigator.currentContext;
    if (currentRoom.value != null || context == null || !context.mounted) {
      return toast('wants you in. Join?', title: p.from.name, look: p.from.look, yes: 'Join', no: 'No', onAnswer: _join);
    }
    final yes = await showCall(context, p.from, (r) => _sheet = r);
    if (call == _calls) _join(yes ?? false);
  }

  /// The call that is open, its sheet, and when the caller stops waiting.
  int _calls = 0;
  Route<Object?>? _sheet;
  Timer? _rings;

  /// Takes the question off the screen, without an answer.
  void _hangUp() {
    _calls++;
    _rings?.cancel();
    toastKey.currentState?.drop(_join);
    if (_sheet case final r? when r.isActive) r.navigator?.removeRoute(r);
    _sheet = null;
  }

  void _missed(Ping p) {
    _hangUp();
    if (!Device.inFront) Device.notify('${p.from.name} wanted you in', 'Ping them back', facePicture(p.from.look));
    toast(p.from.no == null ? 'wanted to play. Ask them back on the Adda' : 'wanted you in. Ping them back', title: p.from.name, look: p.from.look);
  }

  void _join(bool yes) {
    _calls++;
    _rings?.cancel();
    _sheet = null;
    yes ? _answer(Reach.ping.value!) : Reach.refuse(Reach.ping.value!);
  }

  Future<void> _answer(Ping p) async {
    final nav = navigator.currentState;
    if (nav == null || !await _leaveFor(nav)) return;
    nav.popUntil((r) => r.isFirst);
    joinRoom(nav, p.code, passing: p.from.no == null);
  }

  @override
  void dispose() {
    Reach.knocks.removeListener(_onKnock);
    Reach.ping.removeListener(_onPing);
    Reach.met.removeListener(_onMet);
    currentRoom.removeListener(_onRoom);
    _rings?.cancel();
    _links?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: darkBars,
    child: MaterialApp(
      title: 'Toli',
      debugShowCheckedModeBanner: false,
      theme: theme(),
      navigatorKey: navigator,
      // Very large system text is respected up to a size the boards can hold.
      builder: (c, child) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.25,
        child: Snug(
          child: Toaster(key: toastKey, child: child!),
        ),
      ),
      home: const Splash(),
    ),
  );
}

/// An invite that arrived from a link and is not used yet.
final ValueNotifier<String?> invited = ValueNotifier(null);

/// A friend from a tag link who is not added yet.
Player? _tagged;

/// Adds the friend from a tag link once there is a profile, and shows them, ready to ping.
void _openTag() {
  final nav = navigator.currentState, p = _tagged;
  if (nav == null || p == null || store.profile == null || !splashDone) return;
  _tagged = null;
  if (p.no == store.number) return toast('This is your own tag. Send it to a friend');
  final fresh = Reach.add(p), name = store.friends.firstWhere((f) => f.no == p.no).name;
  if (fresh) Sound.play('join');
  toast(fresh ? 'is in your gang now' : 'is in your gang already', title: name, look: p.look);
  if (currentRoom.value != null) return;
  nav.popUntil((r) => r.isFirst);
  openMyGang?.call();
}

/// Opens a waiting invite once there is a profile and no other room.
Future<void> openInvite() async {
  // The first profile was just made: from now on friends can reach this phone.
  Reach.tune();
  _openTag();
  final nav = navigator.currentState, code = invited.value;
  if (nav == null || code == null || store.profile == null || !splashDone) return;
  if (currentRoom.value case final r?) {
    if (r.code == code) {
      invited.value = null;
      return;
    }
    if (!await _leaveFor(nav)) {
      invited.value = null;
      return;
    }
  }
  invited.value = null;
  nav.popUntil((r) => r.isFirst);
  if (nav.mounted && await showInvited(nav.context, code)) joinRoom(nav, code);
}

/// Out of the room this phone is in, if there is one and the player agrees.
Future<bool> _leaveFor(NavigatorState nav) async {
  if (currentRoom.value == null) return true;
  if (!await confirm(nav.context, 'Switch rooms?', 'You are in a room now. Joining another one leaves it.', 'Leave and join')) return false;
  await exitRoom();
  return true;
}
