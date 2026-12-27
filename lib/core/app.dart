import 'package:sqlite3/sqlite3.dart';

import '../modules/clients/clients.dart';
import '../modules/pricelist/pricelist.dart';
import '../modules/quotes/quotes.dart';
import '../modules/settings/settings.dart';

class AppData {
  AppData(this.db, this.directory)
    : clients = ClientRepo(db),
      prices = PriceRepo(db),
      quotes = QuoteRepo(db),
      settings = SettingsRepo(db);
  final Database db;

  /// Katalog roboczy programu (baza, kopie).
  final String directory;
  final ClientRepo clients;
  final PriceRepo prices;
  final QuoteRepo quotes;
  final SettingsRepo settings;
}
