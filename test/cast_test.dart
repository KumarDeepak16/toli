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

  testWidgets('cast sheet', (t) async {
    final looks = <(List<int>, Mood)>[
      for (var b = 0; b < shapeCount; b++) ([b, b, b % eyeCount, b % mouthCount, 0], Mood.idle),
      for (var p = 0; p < peopleCount; p++) ([shapeCount + p, p % 8, p % 5, p % mouthCount, 0], Mood.idle),
      for (var k = 1; k < topperCount; k++) ([(k * 3) % shapeCount, (k * 5) % 8, 0, k % mouthCount, k], Mood.idle),
      for (var b = 0; b < shapeCount; b++) ([b, (b + 3) % 8, 0, 0, 5], Mood.idle),
      for (var b = 0; b < shapeCount; b++) ([b, (b + 5) % 8, 1, 1, 2 + b % 3], Mood.idle),
      for (final m in Mood.values) ([Random(m.index).nextInt(8), m.index % 8, 0, 0, 0], m),
      for (final m in Mood.values) ([shapeCount + m.index, m.index % 8, 0, 0, 0], m),
    ];
    await t.runAsync(() => Art.forLooks(looks.map((l) => l.$1)));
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
