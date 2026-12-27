import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toli/core/app.dart';

void main() => test('app and package versions agree', () {
  expect(RegExp(r'^version: ([\d.]+)\+', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())![1], appVersion);
});
