import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Pilnuje warstw: dane i PDF nie znają ekranów, a `core` nie zna modułów.
void main() {
  Iterable<String> imports(File f) => RegExp(
    r"^(?:import|export) 'package:obwod/([^']+)'",
    multiLine: true,
  ).allMatches(f.readAsStringSync()).map((m) => m.group(1)!);

  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .map((f) => (path: f.path.replaceAll(r'\', '/'), file: f))
      .toList();

  List<String> broken(
    bool Function(String path) from,
    bool Function(String target) to,
  ) => [
    for (final f in files)
      if (from(f.path))
        for (final target in imports(f.file))
          if (to(target)) '${f.path} -> $target',
  ];

  test('dane i PDF nie importują ekranów', () {
    expect(
      broken(
        (p) => p.contains('/data/') || p.contains('/pdf/'),
        (t) => t.contains('/ui/') && !t.startsWith('core/'),
      ),
      isEmpty,
    );
  });

  test('core nie importuje modułów ani aplikacji', () {
    expect(
      broken((p) => p.startsWith('lib/core/'), (t) => !t.startsWith('core/')),
      isEmpty,
    );
  });
}
