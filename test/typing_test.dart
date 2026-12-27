import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/core/app.dart';
import 'package:toli/ui/chat.dart';
import 'package:toli/ui/join.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/profile.dart';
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
