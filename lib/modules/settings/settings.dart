import 'package:sqlite3/sqlite3.dart';

/// Dane firmy drukowane na PDF.
class SettingsRepo {
  SettingsRepo(this.db);
  final Database db;

  static const fields = {
    'company': 'Nazwa firmy',
    'address': 'Adres',
    'nip': 'NIP',
    'phone': 'Telefon',
    'email': 'E-mail',
    'footer': 'Uwagi na wycenie (np. termin ważności)',
  };

  String get(String key) =>
      db
          .select('SELECT value FROM settings WHERE key=?', [key])
          .map((r) => r['value'] as String)
          .firstOrNull ??
      '';

  void set(String key, String value) => db.execute(
    'INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)',
    [key, value],
  );
}
