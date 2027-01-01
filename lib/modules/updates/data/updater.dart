import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:obwod/core/version.dart';
import 'package:obwod/modules/settings/data/settings.dart';
import 'package:obwod/modules/updates/data/delta.dart';

class Update {
  Update(this.version, this.fileName, this.url, this.sha256sum, {this.delta});
  final String version, fileName, url, sha256sum;

  /// Spis plików i paczka do pobrania tylko zmian (Linux).
  final ({String manifest, String sum, String pack})? delta;
}

/// Zwykłe adresy pobierania, nie API: API GitHuba bez logowania ma limit
/// zapytań na adres IP i odpowiada błędem 403.
const _releases = 'https://github.com/$repository/releases';

int compareVersions(String a, String b) {
  final x = a.split('.').map(int.parse).toList();
  final y = b.split('.').map(int.parse).toList();
  // czwarta liczba to numer kompilacji wersji testowej
  for (var i = 0; i < 4; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}

/// Na Androidzie pomijamy pliki TESTOWY (bez stałego klucza): nie da się nimi
/// zaktualizować programu. Wersja testowa ma pliki „obwod-test-…”.
RegExp assetPattern(String os, {bool test = isTestChannel}) {
  final name = test
      ? r'^obwod-test-\d+\.\d+\.\d+\.\d+'
      : r'^obwod-\d+\.\d+\.\d+';
  return RegExp(switch (os) {
    'android' => '$name\\.apk\$',
    'windows' => '$name-windows-setup\\.exe\$',
    _ => '$name-linux\\.tar\\.gz\$',
  });
}

/// Aktualizacja dla tego systemu, jeśli SHA256SUMS wydania wymienia plik
/// nowszy niż [current].
Update? pickUpdate(
  String sums,
  String os,
  String current, {
  bool test = isTestChannel,
}) {
  for (final line in sums.split('\n')) {
    final name = line.trim().split(RegExp(r'\s+')).last.replaceFirst('*', '');
    if (!assetPattern(os, test: test).hasMatch(name)) continue;
    final version = RegExp(r'\d+(\.\d+){2,3}').firstMatch(name)!.group(0)!;
    if (compareVersions(version, current) <= 0) continue;
    // testowe wydanie jest jedno i stale podmieniane
    final base = '$_releases/download/${test ? testTag : 'v$version'}';
    final stem = '${test ? 'obwod-test' : 'obwod'}-$version-linux';
    final sum = sumFor(sums, '$stem.manifest');
    return Update(
      version,
      name,
      '$base/$name',
      sumFor(sums, name)!,
      delta: os == 'linux' && sum != null && sumFor(sums, '$stem.pack') != null
          ? (
              manifest: '$base/$stem.manifest',
              sum: sum,
              pack: '$base/$stem.pack',
            )
          : null,
    );
  }
  return null;
}

/// Znacznik wydania testowego. Inny niż nazwa gałęzi `test`, żeby git ich nie
/// mylił.
const testTag = 'testowa';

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
  const Progress(this.label, [this.done, this.step = 1]);
  final String label;
  final double? done;

  /// Numer etapu na liście [updateSteps].
  final int step;
}

/// Etapy aktualizacji w kolejności, w jakiej pokazuje je okno postępu.
const updateSteps = [
  'Kopia danych',
  'Pobieranie',
  'Sprawdzanie pliku',
  'Instalowanie',
];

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

class HttpStatusException extends HttpException {
  HttpStatusException(int status) : super('Błąd $status');
}

/// Krótki opis błędu: pełny adres z GitHuba nic użytkownikowi nie mówi.
String describeUpdateError(Object e) => switch (e) {
  HttpStatusException() => e.message,
  FileSystemException() => e.message,
  HttpException() ||
  SocketException() ||
  TlsException() ||
  TimeoutException() =>
    'połączenie zostało przerwane. Spróbuj ponownie, najlepiej przez Wi-Fi.',
  _ => '$e',
};

/// Pobiera plik; po zerwaniu połączenia wznawia od miejsca przerwania.
/// Liczą się tylko kolejne próby, które nie przyniosły żadnych danych.
Future<List<int>> download(
  Uri uri, [
  OnProgress? onProgress,
  Duration pause = const Duration(seconds: 2),
]) async {
  var data = BytesBuilder(copy: false);
  var total = -1, failures = 0;
  while (true) {
    final before = data.length;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, 'Obwod/$appVersion');
      if (data.isNotEmpty) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=${data.length}-');
      }
      final response = await request.close();
      final resumed =
          response.statusCode == 206 &&
          (response.headers.value(HttpHeaders.contentRangeHeader) ?? '')
              .startsWith('bytes ${data.length}-');
      if (!resumed) {
        if (response.statusCode != 200) {
          throw HttpStatusException(response.statusCode);
        }
        data = BytesBuilder(copy: false); // serwer przysłał całość od nowa
        total = response.contentLength;
      }
      await for (final part in response.timeout(const Duration(seconds: 60))) {
        data.add(part);
        onProgress?.call(downloadProgress(data.length, total));
      }
      if (total < 0 || data.length >= total) return data.takeBytes();
      throw const HttpException('Niepełny plik');
    } on HttpStatusException {
      rethrow;
    } catch (e) {
      if (e is! IOException && e is! TimeoutException) rethrow;
      failures = data.length > before ? 0 : failures + 1;
      if (failures >= 6) rethrow;
      onProgress?.call(const Progress('Przerwane połączenie, wznawiam…'));
      await Future<void>.delayed(pause * (failures + 1));
    } finally {
      client.close(force: true);
    }
  }
}

Future<List<int>> _get(String url, [OnProgress? onProgress]) {
  final uri = Uri.parse(url);
  if (uri.scheme != 'https') throw const HttpException('Wymagane HTTPS');
  return download(uri, onProgress);
}

/// Punkty z CHANGELOG.md z wersji, dla których [wanted] zwraca prawdę.
/// Punkt zapisany w kilku liniach wraca w całości.
List<String> _points(String changelog, bool Function(String version) wanted) {
  final found = <String>[];
  var inside = false, open = false;
  for (final line in changelog.split('\n')) {
    if (line.startsWith('## ')) {
      inside = wanted(line.substring(3).trim());
      open = false;
    } else if (inside && line.startsWith('- ')) {
      found.add(line.substring(2).trim());
      open = true;
    } else if (open && line.startsWith('  ') && line.trim().isNotEmpty) {
      found.last = '${found.last} ${line.trim()}';
    } else {
      open = false;
    }
  }
  return found;
}

/// Punkty dla jednej wersji.
List<String> changesFor(String changelog, String version) =>
    _points(changelog, (v) => v == version);

/// Wszystko, co doszło po wersji [installed] aż do [version].
List<String> changesSince(String changelog, String installed, String version) =>
    _points(
      changelog,
      (v) =>
          RegExp(r'^\d+\.\d+\.\d+$').hasMatch(v) &&
          compareVersions(v, installed) > 0 &&
          compareVersions(v, version) <= 0,
    );

/// Co nowego od zainstalowanej wersji; pusto, gdy nie da się pobrać.
Future<List<String>> releaseNotes(String version) async {
  try {
    final text = await _get(
      'https://raw.githubusercontent.com/$repository/'
      '${isTestChannel ? 'test' : 'v$version'}/CHANGELOG.md',
    );
    final log = utf8.decode(text);
    // w wersji testowej kolejne kompilacje mają te same punkty
    return isTestChannel
        ? changesFor(log, version.split('.').take(3).join('.'))
        : changesSince(log, appVersion, version);
  } catch (_) {
    return const [];
  }
}

Future<Update?> findUpdate() async {
  final List<int> sums;
  try {
    sums = await _get(
      isTestChannel
          ? '$_releases/download/$testTag/SHA256SUMS'
          : '$_releases/latest/download/SHA256SUMS',
    );
  } on HttpException catch (e) {
    if (e.message == 'Błąd 404') return null; // brak wydania
    rethrow;
  }
  return pickUpdate(utf8.decode(sums), Platform.operatingSystem, appVersion);
}

String get _linuxInstallDir => p.join(
  Platform.environment['HOME'] ?? '',
  '.local',
  'opt',
  isTestChannel ? 'obwod-test' : 'obwod',
);

/// Gdy się nie uda, pobieranie działa dalej bez tego.
Future<void> _keepAwake(bool on) async {
  try {
    await WakelockPlus.toggle(enable: on);
  } catch (_) {}
}

/// Poprzednie pobrane paczki nie mają po co zajmować miejsca.
Future<void> _removeOldDownloads() async {
  try {
    final temp = await getTemporaryDirectory();
    await for (final e in temp.list()) {
      if (e is Directory && p.basename(e.path).startsWith('obwod-update')) {
        await e.delete(recursive: true);
      }
    }
  } catch (_) {} // sprzątanie nie może zatrzymać aktualizacji
}

/// Pobiera, sprawdza sumę i uruchamia instalację.
Future<void> installUpdate(Update u, [OnProgress? onProgress]) async {
  if (Platform.isLinux &&
      !p.isWithin(_linuxInstallDir, Platform.resolvedExecutable)) {
    throw const FileSystemException(
      'Aktualizacja działa po instalacji skryptem install.sh.',
    );
  }
  onProgress?.call(const Progress('Łączenie z GitHubem…'));
  if (u.delta case final delta?) {
    // gdy pobranie samych zmian się nie uda, pobiera się całość
    Directory? bundle;
    try {
      bundle = await _changedOnly(delta, onProgress);
    } catch (_) {
      onProgress?.call(const Progress('Pobieram całą paczkę…'));
    }
    if (bundle != null) await _installLinux(bundle);
  }
  await _removeOldDownloads();
  // uśpiony telefon zrywa połączenie
  await _keepAwake(true);
  final List<int> bytes;
  try {
    bytes = await _get(u.url, onProgress);
  } finally {
    await _keepAwake(false);
  }
  onProgress?.call(const Progress('Sprawdzanie pliku…', null, 2));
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
      null,
      3,
    ),
  );

  if (Platform.isAndroid) {
    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw FileSystemException(
        result.type == ResultType.permissionDenied
            ? 'Zezwól Obwodowi na instalowanie aplikacji w ustawieniach '
                  'telefonu i spróbuj jeszcze raz.'
            : result.message,
      );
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
  final r = await Process.run('tar', ['-xzf', file.path, '-C', dir.path]);
  if (r.exitCode != 0) throw FileSystemException('${r.stderr}');
  await _installLinux(Directory(p.join(dir.path, 'bundle')));
}

/// Składa nową wersję z zainstalowanych plików i pobranych zmian.
Future<Directory> _changedOnly(
  ({String manifest, String sum, String pack}) delta,
  OnProgress? onProgress,
) async {
  final text = await _get(delta.manifest);
  if (sha256.convert(text).toString() != delta.sum) {
    throw const FileSystemException('Spis plików jest uszkodzony.');
  }
  final entries = parseManifest(utf8.decode(text));
  final installed = Directory(_linuxInstallDir);
  final wanted = changed(entries, installed);
  final total = wanted.fold(0, (sum, e) => sum + e.length);
  var done = 0;
  final temp = await (await getTemporaryDirectory()).createTemp('obwod-update');
  final out = Directory(p.join(temp.path, 'bundle'));
  final pack = Uri.parse(delta.pack);
  if (pack.scheme != 'https') throw const HttpException('Wymagane HTTPS');
  await assemble(entries, installed, out, (e) async {
    final bytes = await fetchRange(pack, e.offset, e.length);
    done += bytes.length;
    onProgress?.call(downloadProgress(done, total));
    return bytes;
  });
  return out;
}

Future<Never> _installLinux(Directory bundle) async {
  final r = await Process.run('sh', [p.join(bundle.path, 'install.sh')]);
  if (r.exitCode != 0) throw FileSystemException('${r.stderr}');
  await Process.start(
    p.join(_linuxInstallDir, 'obwod'),
    [],
    mode: ProcessStartMode.detached,
  );
  exit(0);
}

/// Dziennik aktualizacji programu na tym urządzeniu, najnowsze na początku.
List<String> appUpdates(SettingsRepo settings) => [
  for (final l in settings.get('app.history').split('\n'))
    if (l.isNotEmpty) l,
];

/// Dopisuje wersję przy pierwszym uruchomieniu po jej zmianie.
void noteAppVersion(SettingsRepo settings, {DateTime? now}) {
  if (settings.get('app.version') == appVersion) return;
  final t = now ?? DateTime.now();
  String two(int n) => '$n'.padLeft(2, '0');
  final line =
      '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}'
      ' · aplikacja $appVersion';
  settings.set(
    'app.history',
    [line, ...appUpdates(settings)].take(20).join('\n'),
  );
  settings.set('app.version', appVersion);
}
