import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/core/app.dart';
import 'package:toli/games/game.dart';
import 'package:toli/ui/chat.dart';
import 'package:toli/ui/join.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/profile.dart';
import 'package:toli/ui/room_screen.dart';
import 'package:toli/ui/theme.dart';

import 'stage.dart';

/// The keyboard slides in over half a second. A box that is rebuilt from
/// scratch meanwhile loses focus, and the keyboard shuts at once.
void main() {
  setUpAll(() async {
    await loadFonts();
    await openStore();
  });

  Future<void> types(WidgetTester t, Widget screen, {String? open}) async {
    await t.runAsync(loadArt);
    t.view
      ..physicalSize = phones['phone']! * 2
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: theme(),
        builder: (_, w) => Toaster(child: w!),
        home: screen,
      ),
    );
    await t.pump(const Duration(seconds: 1));
    if (open != null) {
      await t.tap(find.text(open));
      await t.pump(const Duration(seconds: 1));
    }
    await t.tap(find.byType(TextField));
    await t.pump();
    final before = t.state(find.byType(EditableText));
    for (var i = 1; i <= 10; i++) {
      t.view.viewInsets = FakeViewPadding(bottom: 60.0 * i);
      await t.pump(const Duration(milliseconds: 40));
    }
    expect(t.state(find.byType(EditableText)), same(before), reason: 'the box was thrown away while the keyboard opened');
    expect(t.testTextInput.isVisible, isTrue, reason: 'keyboard closed by itself');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  }

  testWidgets('guess: type on the number itself, or swipe it', (t) async {
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(1).toList());
    currentRoom.value = h;
    h.put(m: play('guess', [for (final p in h.players.value) p.id], (m) => m.phase == Phase.play, humans: {h.me.id}));
    await t.runAsync(loadArt);
    t.view
      ..physicalSize = phones['small']! * 2
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: theme(),
        builder: (_, w) => Toaster(child: w!),
        home: const RoomScreen(),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    int hidden() => int.parse(RegExp(r'Hide (\d+)').firstMatch(t.widgetList<Pill>(find.byType(Pill)).map((p) => p.label).join('|'))![1]!);
    final start = hidden();
    await t.fling(find.text('$start'), const Offset(0, -80), 1500);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final rolled = hidden();
    expect(rolled, greaterThan(start + 8), reason: 'a quick swipe runs on');

    await t.tap(find.text('$rolled'));
    await t.pump();
    final box = t.state(find.byType(EditableText));
    for (var i = 1; i <= 10; i++) {
      t.view.viewInsets = FakeViewPadding(bottom: 50.0 * i);
      await t.pump(const Duration(milliseconds: 40));
    }
    expect(t.takeException(), isNull, reason: 'fits above the keyboard on a small phone');
    expect(t.state(find.byType(EditableText)), same(box));
    await t.enterText(find.byType(TextField), '7');
    await t.pump();
    expect(hidden(), 7);
    await t.enterText(find.byType(TextField), '999');
    await t.pump();
    expect(t.widgetList<Pill>(find.byType(Pill)).firstWhere((p) => p.label.startsWith('Hide')).onTap, isNull, reason: 'out of range');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
  testWidgets('name on first start', (t) => types(t, const ProfileEdit(first: true)));
  testWidgets('name in profile', (t) => types(t, const ProfileEdit()));
  testWidgets('chat', (t) {
    final h = StageHost(store.profile!, stageFiles())..put(people: friends.take(1).toList());
    return types(t, ChatScreen(h));
  });
  testWidgets(
    'join code',
    (t) => types(
      t,
      Builder(
        builder: (c) => Scaffold(body: Pill('open', onTap: () => showJoin(c))),
      ),
      open: 'open',
    ),
  );
}
