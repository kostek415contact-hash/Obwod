import 'package:flutter/material.dart' show ThemeMode, ValueNotifier;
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
      settings = SettingsRepo(db) {
    theme.value =
        ThemeMode.values.asNameMap()[settings.get('theme')] ?? ThemeMode.system;
  }
  final theme = ValueNotifier(ThemeMode.system);
  void setTheme(ThemeMode mode) {
    settings.set('theme', mode.name);
    theme.value = mode;
  }

  final Database db;

  /// Katalog roboczy programu (baza, kopie).
  final String directory;
  final ClientRepo clients;
  final PriceRepo prices;
  final QuoteRepo quotes;
  final SettingsRepo settings;
}
