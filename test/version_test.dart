import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/app.dart';

void main() {
  test('app and package versions agree', () {
    expect(RegExp(r'^version: ([\d.]+)\+', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())![1], appVersion);
  });
  test('every sound the app asks for is there', () {
    expect([
      for (final f in Sound.files)
        if (!File(f).existsSync()) f,
    ], isEmpty);
    // Names used in code but missing from the list would stay silent.
    final said = {
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        for (final line in f.readAsLinesSync().where((l) => RegExp(r'Sound\.(say|sayOne|play)\(').hasMatch(l)))
          for (final m in RegExp(r"'([a-z_]+)'").allMatches(line.substring(line.indexOf(RegExp(r'Sound\.(say|sayOne|play)\('))))) m[1]!,
    };
    expect(said.where((n) => !Sound.files.any((f) => f.endsWith('/$n.mp3'))), isEmpty);
  });
}
