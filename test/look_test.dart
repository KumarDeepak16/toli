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
      await t.ensureVisible(find.text(tab));
      await t.tap(find.text(tab));
      await settle(t);
      await t.tap(find.bySemanticsLabel('$part $n'));
      await settle(t);
    }
    expect(await saved(t), [1, 2, 1, 3, 2]);
  });

  testWidgets('changing a ready-made person makes your own, and every one is kept', (t) async {
    store.saveProfile('Deepak', [shapeCount + 1, 3, 0, 1, 0]);
    await open(t);
    Future<void> pick(String tab, String label) async {
      final title = find.text(tab);
      await t.ensureVisible(title);
      await t.tap(title);
      await settle(t);
      await t.tap(find.bySemanticsLabel(label));
      await settle(t);
    }

    // What it already has changes nothing.
    await pick('Beard', 'beard 1');
    expect(find.textContaining('Curls'), findsOneWidget);
    await pick('Beard', 'beard 2');
    expect(find.textContaining('Your own'), findsOneWidget);
    await pick('Skin', 'skin 5');
    await pick('Clothes', 'clothes 4');
    await t.tap(find.bySemanticsLabel('clothesColour 5'));
    await settle(t);
    final first = await saved(t);
    expect(first, [shapeCount + 1, 3, 0, 1, 0, 4, 1, 1, 1, 3, 4, 0, 1]);
    expect(store.looks, [first]);

    // It opens on that one again, and another ready-made person makes a second.
    await open(t);
    expect(find.textContaining('Your own, ${bodyCount + 1} of ${bodyCount + 1}'), findsOneWidget);
    // Past the portraits, back to the people.
    for (var i = 0; i <= bodyCount - boss; i++) {
      await t.fling(find.byType(PageView), const Offset(160, 0), 700);
      await settle(t);
    }
    expect(find.textContaining('Bowl cut'), findsOneWidget);
    await pick('Hair', 'hair 11');
    final second = await saved(t);
    expect(store.looks, [first, second]);
    expect(second.sublist(5, 7), [4, 10]);
  });

  testWidgets('the portraits are there for everyone', (t) async {
    await open(t);
    expect(find.text('Cloud, 2 of $bodyCount'), findsOneWidget);
    await t.drag(find.byType(ListView), const Offset(-3000, 0));
    await settle(t);
    await t.tap(find.bySemanticsLabel('who ${boss + 1}'));
    await settle(t);
    expect(find.text('Boss, ${boss + 1} of $bodyCount'), findsOneWidget);
    // A portrait is as it is: only the colour behind can change, for each of them.
    for (final name in ['Queen', 'Vivu', null]) {
      for (final part in ['Skin', 'Eyes', 'Mouth']) {
        expect(find.text(part), findsNothing);
      }
      await t.fling(find.byType(PageView), Offset(name == null ? 160 : -160, 0), 700);
      await settle(t);
      if (name != null) expect(find.textContaining(name), findsOneWidget);
    }
    await t.fling(find.byType(PageView), const Offset(160, 0), 700);
    await settle(t);
    expect(find.textContaining('Boss'), findsOneWidget);
    expect(await saved(t), [boss, 4, 0, 1, 0]);
    // The next ones keep what was picked before him.
    await open(t);
    await t.fling(find.byType(PageView), const Offset(160, 0), 700);
    await settle(t);
    expect(find.textContaining('Bowl cut'), findsOneWidget);
    expect(await saved(t), hasLength(5));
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
