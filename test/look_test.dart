import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/core/app.dart';
import 'package:toli/ui/buddy.dart';
import 'package:toli/ui/kit.dart';
import 'package:toli/ui/profile.dart';
import 'package:toli/ui/theme.dart';

import 'stage.dart';

/// The picker must save exactly what is shown and tapped.
void main() {
  setUp(() async {
    await openStore();
    store.saveProfile('Deepak', [1, 3, 0, 1, 0]);
  });

  Future<void> open(WidgetTester t) async {
    await t.runAsync(loadArt);
    t.view
      ..physicalSize = const Size(393, 852) * 2
      ..devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: theme(),
        home: Toaster(
          child: Builder(
            builder: (c) => Scaffold(body: Pill('edit', onTap: () => Navigator.push(c, screen<void>(const ProfileEdit())))),
          ),
        ),
      ),
    );
    await t.tap(find.text('edit'));
    await settle(t);
  }

  Future<List<int>> saved(WidgetTester t) async {
    await t.tap(find.text('Save'));
    await settle(t);
    final look = store.profile!.look;
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
    return look;
  }

  testWidgets('swiping moves one character at a time', (t) async {
    await open(t);
    await t.fling(find.byType(PageView), const Offset(-160, 0), 700);
    await settle(t);
    expect(await saved(t), [2, 3, 0, 1, 0]);
  });

  testWidgets('tapping a far character picks that one, not those on the way', (t) async {
    await open(t);
    await t.drag(find.byType(ListView), const Offset(-420, 0));
    await settle(t);
    final label = find.bySemanticsLabel('who 9');
    await t.ensureVisible(label);
    await t.tap(label);
    await settle(t);
    expect(await saved(t), [8, 3, 0, 1, 0]);
  });

  testWidgets('colour, eyes, mouth and topper all apply', (t) async {
    await open(t);
    for (final (tab, part, n) in [('Colour', 'colour', 3), ('Eyes', 'eyes', 2), ('Mouth', 'mouth', 4), ('On top', 'top', 3)]) {
      await t.tap(find.text(tab));
      await settle(t);
      await t.tap(find.bySemanticsLabel('$part $n'));
      await settle(t);
    }
    expect(await saved(t), [1, 2, 1, 3, 2]);
  });

  testWidgets('people have no topper tab, and the dice always lands on what it shows', (t) async {
    store.saveProfile('Deepak', [shapeCount, 0, 0, 0, 0]);
    await open(t);
    expect(find.text('On top'), findsNothing);
    await t.tap(find.bySemanticsLabel('Surprise me'));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final shown = t.widgetList<Buddy>(find.byType(Buddy)).firstWhere((b) => b.alive).look;
    expect(await saved(t), shown);
  });
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 14; i++) {
    await t.pump(const Duration(milliseconds: 60));
  }
}
