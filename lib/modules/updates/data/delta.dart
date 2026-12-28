/// Aktualizacja różnicowa na Linuksie. Wydanie ma dodatkowo paczkę, w której
/// każdy plik programu jest spakowany osobno, i spis: suma, położenie w paczce,
/// długość i ścieżka. Pobiera się tylko pliki o innej sumie niż zainstalowane.
/// Bez zależności od Fluttera: tego samego kodu używa tools/pack.dart.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const _header = 'obwod-manifest 1';

class Entry {
  Entry(this.sum, this.offset, this.length, this.executable, this.path);
  final String sum, path;
  final int offset, length;
  final bool executable;
}

String _sumOf(List<int> bytes) => sha256.convert(bytes).toString();

/// Ścieżka ze spisu nie może wyjść poza katalog programu.
bool _safe(String path) =>
    path.isNotEmpty &&
    !path.startsWith('/') &&
    !path.contains(r'\') &&
    !path.split('/').any((part) => part.isEmpty || part == '.' || part == '..');

List<Entry> parseManifest(String text) {
  final lines = const LineSplitter().convert(text);
  if (lines.firstOrNull != _header) {
    throw const FormatException('Nieznany spis plików');
  }
  final line = RegExp(r'^([0-9a-f]{64}) (\d+) (\d+) ([x-]) (.+)$');
  return [
    for (final raw in lines.skip(1))
      () {
        final m = line.firstMatch(raw);
        if (m == null || !_safe(m[5]!)) {
          throw const FormatException('Błędny spis plików');
        }
        return Entry(
          m[1]!,
          int.parse(m[2]!),
          int.parse(m[3]!),
          m[4] == 'x',
          m[5]!,
        );
      }(),
  ];
}

/// Tworzy spis i paczkę z katalogu programu.
(String, List<int>) buildPack(Directory bundle) {
  // w spisie zawsze „/”, także gdy test idzie na Windowsie
  String inside(File file) => file.path
      .substring(bundle.path.length + 1)
      .replaceAll(Platform.pathSeparator, '/');
  final files = bundle.listSync(recursive: true).whereType<File>().toList()
    ..sort((a, b) => inside(a).compareTo(inside(b)));
  final manifest = StringBuffer('$_header\n');
  final pack = BytesBuilder(copy: false);
  for (final file in files) {
    final bytes = file.readAsBytesSync();
    final packed = gzip.encode(bytes);
    final path = inside(file);
    final flag = file.statSync().mode & 0x49 != 0 ? 'x' : '-';
    manifest.writeln(
      '${_sumOf(bytes)} ${pack.length} ${packed.length} $flag $path',
    );
    pack.add(packed);
  }
  return (manifest.toString(), pack.takeBytes());
}

/// Pliki, których nie ma na dysku w tej samej postaci.
List<Entry> changed(List<Entry> entries, Directory installed) => [
  for (final e in entries)
    if (!_same(File('${installed.path}/${e.path}'), e.sum)) e,
];

bool _same(File file, String sum) =>
    file.existsSync() && _sumOf(file.readAsBytesSync()) == sum;

/// Składa w [out] nową wersję: niezmienione pliki z [installed], resztę przez
/// [fetch]. Każdy plik jest sprawdzany sumą ze spisu.
Future<void> assemble(
  List<Entry> entries,
  Directory installed,
  Directory out,
  Future<List<int>> Function(Entry) fetch,
) async {
  final wanted = changed(entries, installed).toSet();
  for (final e in entries) {
    final bytes = wanted.contains(e)
        ? gzip.decode(await fetch(e))
        : File('${installed.path}/${e.path}').readAsBytesSync();
    if (_sumOf(bytes) != e.sum) {
      throw FileSystemException('Zła suma pliku', e.path);
    }
    final file = File('${out.path}/${e.path}');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes, flush: true);
    if (e.executable && !Platform.isWindows) {
      final r = Process.runSync('chmod', ['755', file.path]);
      if (r.exitCode != 0) throw FileSystemException('${r.stderr}', e.path);
    }
  }
}

/// Fragment pliku z serwera (nagłówek Range).
Future<List<int>> fetchRange(Uri uri, int offset, int length) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(uri);
    request.headers.set(
      HttpHeaders.rangeHeader,
      'bytes=$offset-${offset + length - 1}',
    );
    final response = await request.close();
    if (response.statusCode != 206) {
      throw HttpException('Błąd ${response.statusCode}', uri: uri);
    }
    final data = BytesBuilder(copy: false);
    await for (final part in response.timeout(const Duration(seconds: 60))) {
      data.add(part);
    }
    if (data.length != length) throw const HttpException('Niepełny plik');
    return data.takeBytes();
  } finally {
    client.close(force: true);
  }
}
