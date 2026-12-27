import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ta sama wersja w pubspec, programie i CHANGELOG', () {
    final version = RegExp(
      r'^version: ([\d.]+)\+',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;
    expect(
      File('lib/core/version.dart').readAsStringSync(),
      contains("'$version'"),
    );
    expect(File('CHANGELOG.md').readAsStringSync(), contains('## $version\n'));
  });
}
