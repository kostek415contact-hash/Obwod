import 'package:obwod/modules/sync/data/api.dart';

/// Treść kodu QR do połączenia telefonu: adres serwera i e-mail, bez hasła.
String pairingCode(String server, String email) => Uri(
  scheme: 'obwod',
  host: 'polacz',
  queryParameters: {'serwer': server, 'email': email},
).toString();

/// Null, gdy to nie jest kod z programu albo adres jest niedozwolony.
({String server, String email})? readPairing(String code) {
  final uri = Uri.tryParse(code.trim());
  if (uri == null || uri.scheme != 'obwod' || uri.host != 'polacz') return null;
  final server = uri.queryParameters['serwer'];
  if (server == null || server.isEmpty) return null;
  try {
    return (
      server: normalizeServer(server),
      email: uri.queryParameters['email'] ?? '',
    );
  } on FormatException {
    return null;
  }
}
