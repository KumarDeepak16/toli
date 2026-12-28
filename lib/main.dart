import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app.dart';
import 'core/store.dart';
import 'core/usage.dart';
import 'net/code.dart';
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
  store = await Store.open();
  await Calm.init();
  Sound.init();
  unawaited(Art.forLooks([?store.profile?.look]));
  // The games by others keep their own licences, shown with all the rest in About.
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in const [
      ('HexGL', 'hexgl/LICENSE'),
      ('HexGL sounds', 'hexgl/audio-LICENSE'),
      ('Tower Game', 'tower/LICENSE'),
      ('2048', '2048/LICENSE'),
    ]) {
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
    Device.listen((call) async {
      switch (call.method) {
        case 'power':
          Calm.device(call.arguments == true);
        case 'away':
          await _wentAway();
      }
    });
    _links = AppLinks().uriLinkStream.listen((uri) {
      final code = parseCode(uri.toString());
      if (code == null) return;
      invited.value = code;
      WidgetsBinding.instance.addPostFrameCallback((_) => openInvite());
    });
  }

  /// Two minutes in the background: close up so nothing keeps running.
  Future<void> _wentAway() async {
    final hosted = currentRoom.value?.isHost ?? false;
    await exitRoom();
    navigator.currentState?.popUntil((r) => r.isFirst);
    toast(
      hosted ? 'It stays open for two minutes without you' : 'You were away for more than two minutes',
      title: hosted ? 'Your room closed' : 'You left the room',
    );
  }

  @override
  void dispose() {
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
        child: Toaster(key: toastKey, child: child!),
      ),
      home: const Splash(),
    ),
  );
}

/// An invite that arrived from a link and is not used yet.
final ValueNotifier<String?> invited = ValueNotifier(null);

/// Opens a waiting invite once there is a profile and no other room.
Future<void> openInvite() async {
  final nav = navigator.currentState, code = invited.value;
  if (nav == null || code == null || store.profile == null || !splashDone) return;
  if (currentRoom.value case final r?) {
    if (r.code == code) {
      invited.value = null;
      return;
    }
    if (!await confirm(nav.context, 'Switch rooms?', 'You are in a room now. Joining this invite leaves it.', 'Leave and join')) {
      invited.value = null;
      return;
    }
    await exitRoom();
  }
  invited.value = null;
  nav.popUntil((r) => r.isFirst);
  if (nav.mounted && await showInvited(nav.context, code)) joinRoom(nav, code);
}

void goHome(BuildContext context) => Navigator.of(context).pushAndRemoveUntil(screen<void>(const Home()), (_) => false);
