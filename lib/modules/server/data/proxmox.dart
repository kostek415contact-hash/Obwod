import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Dostęp do jednego kontenera na Proxmoksie przez token API.
class PveConfig {
  const PveConfig({
    required this.url,
    required this.node,
    required this.vmid,
    required this.tokenId,
    required this.secret,
    required this.fingerprint,
  });

  final String url, node, tokenId, secret, fingerprint;
  final int vmid;

  /// Kod wypisany przez tools/proxmox-obwod.sh.
  static PveConfig parse(String code) {
    final parts = code.trim().split('|');
    if (parts.length != 7 || parts.first != 'obwod-pve') {
      throw const FormatException(
        'To nie jest kod z Proxmoxa. Zaczyna się od „obwod-pve|”.',
      );
    }
    return PveConfig.check(
      url: parts[1],
      node: parts[2],
      vmid: parts[3],
      tokenId: parts[4],
      secret: parts[5],
      fingerprint: parts[6],
    );
  }

  /// Sprawdza pola wpisane ręcznie.
  static PveConfig check({
    required String url,
    required String node,
    required String vmid,
    required String tokenId,
    required String secret,
    required String fingerprint,
  }) {
    var address = url.trim();
    if (!address.contains('://')) address = 'https://$address';
    final uri = Uri.tryParse(address);
    final local = uri?.host == '127.0.0.1';
    if (uri == null || uri.host.isEmpty || (uri.scheme != 'https' && !local)) {
      throw const FormatException('Adres Proxmoxa musi zaczynać się od https.');
    }
    final number = int.tryParse(vmid.trim());
    if (number == null) {
      throw const FormatException('Numer kontenera to same cyfry.');
    }
    // nazwy trafiają do ścieżki i nagłówka
    if (!RegExp(r'^[A-Za-z0-9.-]+$').hasMatch(node.trim())) {
      throw const FormatException('Niepoprawna nazwa węzła.');
    }
    if (!RegExp(r'^[^\s!=]+@[^\s!=]+![^\s!=]+$').hasMatch(tokenId.trim()) ||
        !RegExp(r'^[A-Za-z0-9-]+$').hasMatch(secret.trim())) {
      throw const FormatException('Niepoprawny token API.');
    }
    final print = fingerprint.replaceAll(RegExp(r'[:\s]'), '').toLowerCase();
    if (print.isNotEmpty && !RegExp(r'^[0-9a-f]{64}$').hasMatch(print)) {
      throw const FormatException('Odcisk certyfikatu to 64 znaki SHA-256.');
    }
    return PveConfig(
      url: uri.hasPort ? uri.origin : '${uri.scheme}://${uri.host}:8006',
      node: node.trim(),
      vmid: number,
      tokenId: tokenId.trim(),
      secret: secret.trim(),
      fingerprint: print,
    );
  }
}

class PveException implements Exception {
  const PveException(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef PveStatus = ({
  String name,
  bool running,
  int uptime,
  double cpu,
  int cores,
  int memory,
  int maxMemory,
  int disk,
  int maxDisk,
  bool onBoot,
});

typedef PveSnapshot = ({String name, String description, DateTime? time});

class Proxmox {
  Proxmox(this.config, {this.poll = const Duration(seconds: 1)});
  final PveConfig config;

  /// Jak często pytać, czy zadanie się skończyło.
  final Duration poll;

  String get _node => '/api2/json/nodes/${config.node}';
  String get _lxc => '$_node/lxc/${config.vmid}';

  Future<dynamic> _call(
    String method,
    String path, [
    Map<String, String>? form,
  ]) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      // Proxmox ma własny certyfikat: przyjmujemy tylko ten o znanym odcisku
      ..badCertificateCallback = (certificate, host, port) =>
          config.fingerprint.isNotEmpty &&
          sha256.convert(certificate.der).toString() == config.fingerprint;
    try {
      final request = await client.openUrl(
        method,
        Uri.parse('${config.url}$path'),
      );
      request.headers.set(
        'authorization',
        'PVEAPIToken=${config.tokenId}=${config.secret}',
      );
      if (form == null) {
        request.contentLength = 0;
      } else {
        request.headers.set(
          'content-type',
          'application/x-www-form-urlencoded',
        );
        // pveproxy nie przyjmuje treści bez podanej długości
        final body = utf8.encode(Uri(queryParameters: form).query);
        request.contentLength = body.length;
        request.add(body);
      }
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final text = await utf8.decodeStream(response);
      if (response.statusCode >= 300) {
        throw PveException(switch (response.statusCode) {
          401 => 'Proxmox nie przyjął tokenu.',
          403 => 'Token nie ma do tego prawa: ${response.reasonPhrase}',
          _ => 'Proxmox: ${response.reasonPhrase} (${response.statusCode})',
        });
      }
      return (jsonDecode(text) as Map<String, dynamic>)['data'];
    } on HandshakeException {
      throw const PveException(
        'Certyfikat Proxmoxa nie zgadza się z zapisanym odciskiem. Jeśli go '
        'wymieniłeś, wygeneruj nowy kod.',
      );
    } on SocketException {
      throw const PveException(
        'Nie ma połączenia z Proxmoksem. Sprawdź sieć albo VPN.',
      );
    } finally {
      client.close();
    }
  }

  /// Czeka na koniec zadania, które Proxmox wykonuje w tle.
  Future<void> _task(dynamic id) async {
    if (id is! String || !id.startsWith('UPID:')) return;
    final path = '$_node/tasks/${Uri.encodeComponent(id)}/status';
    for (var i = 0; i < 300; i++) {
      final task = await _call('GET', path) as Map<String, dynamic>;
      if (task['status'] == 'stopped') {
        final end = '${task['exitstatus']}';
        if (end == 'OK' || end.startsWith('WARNINGS')) return;
        throw PveException('Proxmox: $end');
      }
      await Future<void>.delayed(poll);
    }
    throw const PveException('Proxmox nie skończył zadania. Sprawdź w panelu.');
  }

  static int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  Future<PveStatus> status() async {
    final s = await _call('GET', '$_lxc/status/current') as Map;
    final c = await _call('GET', '$_lxc/config') as Map;
    return (
      name: '${s['name'] ?? c['hostname'] ?? ''}',
      running: s['status'] == 'running',
      uptime: _int(s['uptime']),
      cpu: (s['cpu'] as num?)?.toDouble() ?? 0,
      cores: _int(c['cores'] ?? s['cpus']),
      memory: _int(s['mem']),
      maxMemory: _int(s['maxmem']),
      disk: _int(s['disk']),
      maxDisk: _int(s['maxdisk']),
      onBoot: _int(c['onboot']) == 1,
    );
  }

  Future<void> start() async =>
      _task(await _call('POST', '$_lxc/status/start'));

  /// Porządne zamknięcie, nie odcięcie prądu.
  Future<void> stop() async =>
      _task(await _call('POST', '$_lxc/status/shutdown'));

  Future<void> reboot() async =>
      _task(await _call('POST', '$_lxc/status/reboot'));

  Future<void> resize({required int cores, required int memory}) async =>
      _call('PUT', '$_lxc/config', {'cores': '$cores', 'memory': '$memory'});

  /// Od najnowszej.
  Future<List<PveSnapshot>> snapshots() async {
    final list = await _call('GET', '$_lxc/snapshot') as List;
    final found = [
      for (final s in list.cast<Map<String, dynamic>>())
        // „current” to obecny stan, nie migawka
        if (s['name'] != 'current')
          (
            name: '${s['name']}',
            description: '${s['description'] ?? ''}'.trim(),
            time: s['snaptime'] == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(
                    _int(s['snaptime']) * 1000,
                  ),
          ),
    ];
    final zero = DateTime(0);
    return found..sort((a, b) {
      final byTime = (b.time ?? zero).compareTo(a.time ?? zero);
      return byTime != 0 ? byTime : b.name.compareTo(a.name);
    });
  }

  Future<void> snapshot(DateTime now) async {
    String two(int n) => '$n'.padLeft(2, '0');
    final name =
        'obwod-${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
    await _task(
      await _call('POST', '$_lxc/snapshot', {
        'snapname': name,
        'description': 'Zrobiona z programu',
      }),
    );
  }

  /// Przywraca stan z migawki i uruchamia kontener, jeśli stoi.
  Future<void> rollback(String name) async {
    await _task(
      await _call(
        'POST',
        '$_lxc/snapshot/${Uri.encodeComponent(name)}/rollback',
      ),
    );
    if (!(await status()).running) await start();
  }

  Future<void> deleteSnapshot(String name) async => _task(
    await _call('DELETE', '$_lxc/snapshot/${Uri.encodeComponent(name)}'),
  );
}
