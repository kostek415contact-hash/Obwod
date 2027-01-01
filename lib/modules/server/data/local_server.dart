import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'package:obwod/core/version.dart';

/// Ta sama wersja co w tools/pocketbase-setup.sh i w testach na GitHubie.
const pocketbaseVersion = '0.43.3';

const _download =
    'https://ganigeorgiev.com/meta/pocketbase/pocketbase/download/v$pocketbaseVersion';

/// Czy na tym urządzeniu można uruchomić serwer (tylko komputer).
bool get canRunServer => Platform.isLinux || Platform.isWindows;

/// Zasady kolekcji zapisane w programie (te same pliki, których używa Proxmox).
Future<Map<String, String>> bundledMigrations() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  return {
    for (final name in manifest.listAssets())
      if (name.startsWith('server/pb_migrations/'))
        p.posix.basename(name): await rootBundle.loadString(name),
  };
}

/// Serwer synchronizacji (PocketBase) na tym komputerze. Działa tak długo jak
/// program; dane leżą w katalogu programu.
/// Losowe hasło konta administratora. Zaczyna się literą, bo hasło z „-” na
/// początku PocketBase czyta jako opcję wiersza poleceń.
String adminPassword(Random random) =>
    'P${base64Url.encode([for (var i = 0; i < 30; i++) random.nextInt(256)])}';

class LocalServer {
  LocalServer(
    this.directory, {
    this.port = isTestChannel ? 8091 : 8090,
    this.download = _download,
    this.migrations = bundledMigrations,
  });

  final String directory;
  final int port;
  final String download;
  final Future<Map<String, String>> Function() migrations;

  Process? _process;
  IOSink? _log;

  String get executable =>
      p.join(directory, Platform.isWindows ? 'pocketbase.exe' : 'pocketbase');
  String get dataDirectory => p.join(directory, 'pb_data');
  File get _version => File(p.join(directory, 'wersja'));
  File get _pid => File(p.join(directory, 'pid'));
  File get _autostart => File(p.join(directory, 'autostart'));
  File get logFile => File(p.join(directory, 'serwer.log'));

  bool get installed =>
      File(executable).existsSync() &&
      _version.existsSync() &&
      _version.readAsStringSync() == pocketbaseVersion;

  bool get autostart => _autostart.existsSync();
  set autostart(bool value) {
    if (value) {
      _autostart.createSync(recursive: true);
    } else if (_autostart.existsSync()) {
      _autostart.deleteSync();
    }
  }

  /// Pobiera PocketBase i sprawdza sumę kontrolną, zanim go zapisze.
  Future<void> install([void Function(int percent)? progress]) async {
    final system = Platform.isWindows ? 'windows' : 'linux';
    final zip = 'pocketbase_${pocketbaseVersion}_${system}_amd64.zip';
    final sums = utf8.decode(await _fetch('$download/checksums.txt'));
    final expected = [
      for (final line in const LineSplitter().convert(sums))
        if (line.trim().endsWith(' $zip')) line.trim().split(' ').first,
    ].firstOrNull;
    if (expected == null) {
      throw const FormatException('Brak sumy kontrolnej serwera.');
    }
    final bytes = await _fetch('$download/$zip', progress);
    if (sha256.convert(bytes).toString() != expected) {
      throw const FormatException(
        'Pobrany plik jest uszkodzony (zła suma kontrolna). Spróbuj ponownie.',
      );
    }
    final file = ZipDecoder()
        .decodeBytes(bytes)
        .findFile(p.basename(executable));
    if (file == null) throw const FormatException('W paczce nie ma serwera.');
    Directory(directory).createSync(recursive: true);
    File(executable).writeAsBytesSync(file.content, flush: true);
    if (!Platform.isWindows) await Process.run('chmod', ['755', executable]);
    _version.writeAsStringSync(pocketbaseVersion);
  }

  Future<List<int>> _fetch(
    String url, [
    void Function(int percent)? progress,
  ]) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final response = await (await client.getUrl(Uri.parse(url))).close();
      if (response.statusCode != 200) {
        throw HttpException('Błąd pobierania ${response.statusCode}');
      }
      final data = <int>[];
      await for (final part in response.timeout(const Duration(seconds: 30))) {
        data.addAll(part);
        if (response.contentLength > 0) {
          progress?.call(data.length * 100 ~/ response.contentLength);
        }
      }
      return data;
    } finally {
      client.close(force: true);
    }
  }

  /// Czy pod portem odpowiada PocketBase.
  Future<bool> healthy() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 1);
    try {
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port/api/health'),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 2),
      );
      final body = await utf8.decodeStream(response);
      return response.statusCode == 200 && body.contains('"code":200');
    } on Exception {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// Czy serwer uruchomiony przez program działa (także po jego awarii).
  Future<bool> running() async =>
      await healthy() && (_process != null || await _leftover() != null);

  /// Numer procesu serwera, który został po poprzednim uruchomieniu.
  Future<int?> _leftover() async {
    if (!_pid.existsSync()) return null;
    final pid = int.tryParse(_pid.readAsStringSync());
    if (pid == null) return null;
    // numer mógł już dostać inny program
    if (Platform.isWindows) {
      final r = await Process.run('tasklist', ['/FI', 'PID eq $pid', '/NH']);
      return '${r.stdout}'.contains('pocketbase') ? pid : null;
    }
    final line = File('/proc/$pid/cmdline');
    if (!line.existsSync()) return null;
    return utf8
            .decode(line.readAsBytesSync(), allowMalformed: true)
            .contains(dataDirectory)
        ? pid
        : null;
  }

  Future<void> start() async {
    if (await running()) return;
    if (await healthy()) {
      throw FormatException(
        'Na porcie $port działa już inny serwer. Wyłącz go i spróbuj ponownie.',
      );
    }
    if (!installed) await install();
    final folder = Directory(p.join(directory, 'pb_migrations'))
      ..createSync(recursive: true);
    for (final m in (await migrations()).entries) {
      File(p.join(folder.path, m.key)).writeAsStringSync(m.value);
    }
    final dirs = ['--dir=$dataDirectory', '--migrationsDir=${folder.path}'];
    if (!Directory(dataDirectory).existsSync()) {
      // Bez konta administratora PocketBase otwiera własny kreator w
      // przeglądarce. Hasło jest losowe i nigdzie nie zostaje.
      final password = adminPassword(Random.secure());
      final r = await Process.run(executable, [
        'superuser',
        'upsert',
        'admin@obwod.example.com',
        password,
        ...dirs,
      ]);
      if (r.exitCode != 0) {
        throw FormatException('Serwer nie przygotował danych: ${r.stderr}');
      }
    }
    final process = await Process.start(executable, [
      'serve',
      '--http=0.0.0.0:$port',
      ...dirs,
    ]);
    _process = process;
    _pid.writeAsStringSync('${process.pid}');
    final log = _log = logFile.openWrite();
    void write(List<int> data) {
      if (_log == log) log.add(data);
    }

    process.stdout.listen(write);
    process.stderr.listen(write);
    var ended = false;
    unawaited(
      process.exitCode.then((_) {
        ended = true;
        if (_process == process) _process = null;
      }),
    );
    for (var i = 0; i < 100 && !ended; i++) {
      if (await healthy()) return;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await stop();
    throw FormatException(
      'Serwer się nie uruchomił. Szczegóły w pliku ${logFile.path}',
    );
  }

  Future<void> stop() async {
    final process = _process;
    _process = null;
    if (process != null) {
      process.kill();
      await process.exitCode.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          process.kill(ProcessSignal.sigkill);
          return -1;
        },
      );
    } else {
      final pid = await _leftover();
      if (pid != null) Process.killPid(pid);
    }
    final log = _log;
    _log = null;
    await log?.close();
    if (_pid.existsSync()) _pid.deleteSync();
  }
}

final _servers = <String, LocalServer>{};

/// Jeden serwer na komputer, wspólny dla wszystkich baz w programie.
LocalServer localServer(String root) =>
    _servers.putIfAbsent(root, () => LocalServer(p.join(root, 'serwer')));

/// Adresy tego komputera w sieci domowej, najbardziej prawdopodobny pierwszy.
Future<List<String>> lanAddresses() async {
  final found = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return sortAddresses([
    for (final i in found)
      for (final a in i.addresses) (i.name, a.address),
  ]);
}

/// Bez sieci wirtualnych (Docker, maszyny wirtualne), najpierw 192.168.
List<String> sortAddresses(List<(String, String)> addresses) {
  final virtual = RegExp(
    r'^(docker|br-|veth|virbr|podman|vmnet|vboxnet|vEthernet)',
  );
  int rank(String a) => a.startsWith('192.168.')
      ? 0
      : a.startsWith('10.')
      ? 1
      : 2;
  return [
    for (final (name, a) in addresses)
      if (!virtual.hasMatch(name) &&
          !a.startsWith('127.') &&
          !a.startsWith('169.254.'))
        a,
  ]..sort((a, b) => rank(a).compareTo(rank(b)));
}
