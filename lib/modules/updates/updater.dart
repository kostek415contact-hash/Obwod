import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/version.dart';

class Update {
  Update(this.version, this.fileName, this.url, this.sumsUrl);
  final String version, fileName, url, sumsUrl;
}

int compareVersions(String a, String b) {
  final x = a.split('.').map(int.parse).toList();
  final y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

/// Na Androidzie pomijamy pliki TESTOWY: nie da się nimi zaktualizować programu.
RegExp assetPattern(String os) => switch (os) {
  'android' => RegExp(r'^obwod-\d+\.\d+\.\d+\.apk$'),
  'windows' => RegExp(r'^obwod-\d+\.\d+\.\d+-windows-setup\.exe$'),
  _ => RegExp(r'^obwod-\d+\.\d+\.\d+-linux\.tar\.gz$'),
};

/// Najnowsze wydanie nowsze niż [current], które ma plik dla tego systemu.
Update? pickUpdate(List<dynamic> releases, String os, String current) {
  Update? best;
  for (final r in releases.cast<Map<String, dynamic>>()) {
    final tag = r['tag_name'] as String? ?? '';
    final m = RegExp(r'^v(\d+\.\d+\.\d+)$').firstMatch(tag);
    if (m == null || r['draft'] == true) continue;
    final version = m.group(1)!;
    if (compareVersions(version, best?.version ?? current) <= 0) continue;
    String? name, url, sums;
    for (final a in (r['assets'] as List).cast<Map<String, dynamic>>()) {
      final n = a['name'] as String;
      final u = a['browser_download_url'] as String;
      if (n == 'SHA256SUMS') sums = u;
      if (assetPattern(os).hasMatch(n)) {
        name = n;
        url = u;
      }
    }
    if (name != null && sums != null) best = Update(version, name, url!, sums);
  }
  return best;
}

/// Suma z pliku SHA256SUMS dla podanej nazwy.
String? sumFor(String sums, String name) {
  for (final line in sums.split('\n')) {
    final f = line.trim().split(RegExp(r'\s+'));
    if (f.length == 2 && f[1].replaceFirst('*', '') == name) return f[0];
  }
  return null;
}

Future<List<int>> _get(String url) async {
  final uri = Uri.parse(url);
  if (uri.scheme != 'https') throw const HttpException('Wymagane HTTPS');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(uri);
    request.headers.set(HttpHeaders.userAgentHeader, 'Obwod/$appVersion');
    final response = await request.close();
    if (response.statusCode != 200) {
      throw HttpException('Błąd ${response.statusCode}');
    }
    return await response
        .timeout(const Duration(seconds: 60))
        .fold<List<int>>([], (all, part) => all..addAll(part));
  } finally {
    client.close(force: true);
  }
}

Future<Update?> findUpdate() async {
  final body = await _get(
    'https://api.github.com/repos/$repository/releases?per_page=20',
  );
  return pickUpdate(
    jsonDecode(utf8.decode(body)) as List,
    Platform.operatingSystem,
    appVersion,
  );
}

String get _linuxInstallDir =>
    p.join(Platform.environment['HOME'] ?? '', '.local', 'opt', 'obwod');

/// Pobiera, sprawdza sumę i uruchamia instalację.
Future<void> installUpdate(Update u) async {
  if (Platform.isLinux &&
      !p.isWithin(_linuxInstallDir, Platform.resolvedExecutable)) {
    throw const FileSystemException(
      'Aktualizacja działa po instalacji skryptem install.sh.',
    );
  }
  final bytes = await _get(u.url);
  final expected = sumFor(utf8.decode(await _get(u.sumsUrl)), u.fileName);
  if (expected == null || sha256.convert(bytes).toString() != expected) {
    throw const FileSystemException('Pobrany plik jest uszkodzony.');
  }
  final dir = await (await getTemporaryDirectory()).createTemp('obwod-update');
  final file = File(p.join(dir.path, u.fileName));
  await file.writeAsBytes(bytes, flush: true);

  if (Platform.isAndroid) {
    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw FileSystemException(result.message);
    }
    return;
  }
  if (Platform.isWindows) {
    await Process.start(file.path, [
      '/SILENT',
      '/CLOSEAPPLICATIONS',
    ], mode: ProcessStartMode.detached);
    exit(0);
  }
  for (final cmd in [
    ['tar', '-xzf', file.path, '-C', dir.path],
    ['sh', p.join(dir.path, 'bundle', 'install.sh')],
  ]) {
    final r = await Process.run(cmd.first, cmd.sublist(1));
    if (r.exitCode != 0) throw FileSystemException('${r.stderr}');
  }
  await Process.start(
    p.join(_linuxInstallDir, 'obwod'),
    [],
    mode: ProcessStartMode.detached,
  );
  exit(0);
}
