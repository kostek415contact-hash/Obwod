import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/version.dart';

class Update {
  Update(this.version, this.fileName, this.url, this.sha256sum);
  final String version, fileName, url, sha256sum;
}

/// Zwykłe adresy pobierania, nie API: API GitHuba bez logowania ma limit
/// zapytań na adres IP i odpowiada błędem 403.
const _releases = 'https://github.com/$repository/releases';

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

/// Aktualizacja dla tego systemu, jeśli SHA256SUMS ostatniego wydania wymienia
/// plik nowszy niż [current].
Update? pickUpdate(String sums, String os, String current) {
  for (final line in sums.split('\n')) {
    final name = line.trim().split(RegExp(r'\s+')).last.replaceFirst('*', '');
    if (!assetPattern(os).hasMatch(name)) continue;
    final version = RegExp(r'\d+\.\d+\.\d+').firstMatch(name)!.group(0)!;
    if (compareVersions(version, current) <= 0) continue;
    return Update(
      version,
      name,
      '$_releases/download/v$version/$name',
      sumFor(sums, name)!,
    );
  }
  return null;
}

/// Suma z pliku SHA256SUMS dla podanej nazwy.
String? sumFor(String sums, String name) {
  for (final line in sums.split('\n')) {
    final f = line.trim().split(RegExp(r'\s+'));
    if (f.length == 2 && f[1].replaceFirst('*', '') == name) return f[0];
  }
  return null;
}

/// Etap aktualizacji do pokazania użytkownikowi. [done] od 0 do 1,
/// null gdy nie da się go policzyć.
class Progress {
  const Progress(this.label, [this.done]);
  final String label;
  final double? done;
}

typedef OnProgress = void Function(Progress);

Progress downloadProgress(int received, int total) {
  String mb(int b) => (b / 1048576).toStringAsFixed(1).replaceAll('.', ',');
  if (total <= 0) return Progress('Pobieranie: ${mb(received)} MB');
  final part = (received / total).clamp(0.0, 1.0);
  return Progress(
    'Pobieranie: ${mb(received)} z ${mb(total)} MB (${(part * 100).floor()}%)',
    part,
  );
}

Future<List<int>> _get(String url, [OnProgress? onProgress]) async {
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
    final data = BytesBuilder(copy: false);
    await for (final part in response.timeout(const Duration(seconds: 60))) {
      data.add(part);
      onProgress?.call(downloadProgress(data.length, response.contentLength));
    }
    return data.takeBytes();
  } finally {
    client.close(force: true);
  }
}

Future<Update?> findUpdate() async {
  final List<int> sums;
  try {
    sums = await _get('$_releases/latest/download/SHA256SUMS');
  } on HttpException catch (e) {
    if (e.message == 'Błąd 404') return null; // brak wydania
    rethrow;
  }
  return pickUpdate(utf8.decode(sums), Platform.operatingSystem, appVersion);
}

String get _linuxInstallDir =>
    p.join(Platform.environment['HOME'] ?? '', '.local', 'opt', 'obwod');

/// Pobiera, sprawdza sumę i uruchamia instalację.
Future<void> installUpdate(Update u, [OnProgress? onProgress]) async {
  if (Platform.isLinux &&
      !p.isWithin(_linuxInstallDir, Platform.resolvedExecutable)) {
    throw const FileSystemException(
      'Aktualizacja działa po instalacji skryptem install.sh.',
    );
  }
  onProgress?.call(const Progress('Łączenie z GitHubem…'));
  final bytes = await _get(u.url, onProgress);
  onProgress?.call(const Progress('Sprawdzanie pliku…'));
  if (sha256.convert(bytes).toString() != u.sha256sum) {
    throw const FileSystemException('Pobrany plik jest uszkodzony.');
  }
  final dir = await (await getTemporaryDirectory()).createTemp('obwod-update');
  final file = File(p.join(dir.path, u.fileName));
  await file.writeAsBytes(bytes, flush: true);
  onProgress?.call(
    Progress(
      Platform.isAndroid
          ? 'Otwieranie instalatora…'
          : 'Instalowanie, program uruchomi się ponownie…',
    ),
  );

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
