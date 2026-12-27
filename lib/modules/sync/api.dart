import 'dart:convert';
import 'dart:io';

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

/// http tylko w sieci domowej i przez VPN; poza nią wymagane https.
String normalizeServer(String input) {
  var s = input.trim();
  if (!s.contains('://')) s = 'http://$s';
  final u = Uri.tryParse(s);
  if (u == null || u.host.isEmpty || !['http', 'https'].contains(u.scheme)) {
    throw const FormatException('Niepoprawny adres serwera.');
  }
  if (u.scheme == 'http' && !isLocalHost(u.host)) {
    throw const FormatException(
      'Adres spoza sieci domowej wymaga https (albo użyj VPN i adresu 192.168…).',
    );
  }
  return u.origin;
}

bool isLocalHost(String host) {
  if (host == 'localhost' ||
      host.endsWith('.local') ||
      host.endsWith('.lan') ||
      host.endsWith('.home.arpa')) {
    return true;
  }
  final ip = InternetAddress.tryParse(host);
  if (ip == null || ip.type != InternetAddressType.IPv4) return false;
  final b = ip.rawAddress;
  return b[0] == 10 ||
      b[0] == 127 ||
      (b[0] == 172 && b[1] >= 16 && b[1] < 32) ||
      (b[0] == 192 && b[1] == 168);
}

/// Minimalny klient PocketBase.
class Api {
  Api(this.server, [this.token]);
  final String server;
  String? token;

  Future<Map<String, dynamic>> call(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final uri = Uri.parse('$server$path').replace(queryParameters: query);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      return await () async {
        final request = await client.openUrl(method, uri);
        // token nie może trafić pod inny adres
        request.followRedirects = false;
        if (token != null) request.headers.set('authorization', token!);
        if (body != null) {
          request.headers.contentType = ContentType.json;
          request.add(utf8.encode(jsonEncode(body)));
        }
        final response = await request.close();
        final text = await utf8.decodeStream(response);
        final json = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
        if (response.statusCode >= 300 || json is! Map<String, dynamic>) {
          final message = json is Map ? json['message'] : null;
          throw ApiException(
            response.statusCode,
            '${message ?? 'Błąd serwera'} (${response.statusCode})',
          );
        }
        return json;
      }().timeout(const Duration(seconds: 30));
    } finally {
      client.close(force: true);
    }
  }
}
