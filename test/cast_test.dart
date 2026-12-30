import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toli/ui/buddy.dart';

import 'stage.dart';

/// One picture with every body, eye, mouth, mood and topper, to check fit by eye.
void main() {
  setUpAll(() async {
    await loadFonts();
    await openStore();
  });

  testWidgets('people in parts: next to the ready-made ones, and mixed', (t) async {
    final rng = Random(5);
    final looks = [
      for (var p = 0; p < peopleCount; p++) ...[
        [shapeCount + p, p % 8, 0, 1, 0],
        Parts.open([shapeCount + p, p % 8, 0, 1, 0]),
      ],
      for (var h = 0; h < Parts.hair.count; h++) [9, h % 8, 0, 1, 0, 3, h, 0, h % 4, h % 6, h, 13 - h, h % 6],
      for (var i = 0; i < 23; i++) [9 + i % 10, i % 8, i % 5, i % mouthCount, 0, for (final p in Parts.values) rng.nextInt(p.count)],
      // Numbers from who knows where still draw someone.
      [31, 31, 31, 31, 31, ...List.filled(8, 31)],
      [0, 1, 0, 1, 2, ...List.filled(8, 1)],
    ];
    expect({for (final l in looks) ...Art.namesFor(l)}.where((n) => n.startsWith('m')), hasLength(greaterThan(25)));
    await t.runAsync(() => Art.forLooks(looks));
    await shoot(
      t,
      '00-parts',
      on: ['tablet'],
      () => Scaffold(body: Wrap(children: [for (final l in looks) Buddy(l, size: 128, alive: false)])),
    );
  });
  testWidgets('cast sheet', (t) async {
    final looks = <(List<int>, Mood)>[
      for (var b = 0; b < shapeCount; b++) ([b, b, b % eyeCount, b % mouthCount, 0], Mood.idle),
      for (var p = 0; p < peopleCount; p++) ([shapeCount + p, p % 8, p % 5, p % mouthCount, 0], Mood.idle),
      for (var k = 1; k < topperCount; k++) ([(k * 3) % shapeCount, (k * 5) % 8, 0, k % mouthCount, k], Mood.idle),
      for (var b = 0; b < shapeCount; b++) ([b, (b + 3) % 8, 0, 0, 5], Mood.idle),
      for (var b = 0; b < shapeCount; b++) ([b, (b + 5) % 8, 1, 1, 2 + b % 3], Mood.idle),
      for (final m in Mood.values) ([Random(m.index).nextInt(8), m.index % 8, 0, 0, 0], m),
      for (final m in Mood.values) ([shapeCount + m.index, m.index % 8, 0, 0, 0], m),
      for (var p = boss; p < bodyCount; p++)
        for (final m in Mood.values) ([p, 4, 0, 1, 0], m),
    ];
    await t.runAsync(() => Future.wait([for (final (l, m) in looks) ...Art.namesFor(l, m).map(Art.load)]));
    // Every mood has its picture in the app.
    for (var p = boss; p < bodyCount; p++) {
      expect({
        for (final m in Mood.values) Art.namesFor([p, 4, 0, 1, 0], m).first,
      }, hasLength(6));
    }
    await shoot(
      t,
      '00-cast',
      on: ['tablet'],
      () => Scaffold(
        body: Wrap(children: [for (final (l, m) in looks) Buddy(l, size: 100, mood: m, alive: false)]),
      ),
    );
  });
}
