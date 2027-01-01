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
    'bank': 'Numer konta (na pro formę)',
    'vat_exempt': 'Zwolniony z VAT',
    'vat_basis': 'Podstawa zwolnienia z VAT',
  };

  String get(String key) =>
      db
          .select('SELECT value FROM settings WHERE key=?', [key])
          .map((r) => r['value'] as String)
          .firstOrNull ??
      '';

  /// Logo jako base64. Osobno od [fields], bo to nie pole formularza.
  /// Pusta wartość: logo usunięte.
  static const logo = 'company.logo';

  bool has(String key) =>
      db.select('SELECT 1 FROM settings WHERE key=?', [key]).isNotEmpty;

  void set(String key, String value) => db.execute(
    'INSERT OR REPLACE INTO settings(key,value) VALUES(?,?)',
    [key, value],
  );
}
