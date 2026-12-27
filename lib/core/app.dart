import 'package:flutter/material.dart' show ThemeMode, ValueNotifier;
import 'package:sqlite3/sqlite3.dart';

import '../modules/boards/boards.dart';
import '../modules/clients/clients.dart';
import '../modules/clients/visits.dart';
import '../modules/databases/databases.dart';
import '../modules/jobs/jobs.dart';
import '../modules/payments/payments.dart';
import '../modules/photos/photos.dart';
import '../modules/pricelist/pricelist.dart';
import '../modules/protocols/protocols.dart';
import '../modules/quotes/quotes.dart';
import '../modules/settings/settings.dart';
import '../modules/shopping/shopping.dart';
import '../modules/stock/stock.dart';
import '../modules/sync/api.dart';
import '../modules/sync/sync.dart';

class AppData {
  AppData(this.db, this.directory)
    : clients = ClientRepo(db),
      prices = PriceRepo(db),
      quotes = QuoteRepo(db),
      protocols = ProtocolRepo(db),
      shopping = ShoppingRepo(db),
      settings = SettingsRepo(db),
      photos = PhotoRepo(db, directory),
      visits = VisitRepo(db),
      boards = BoardRepo(db),
      payments = PaymentRepo(db),
      jobs = JobRepo(db),
      stock = StockRepo(db),
      sync = Sync(db, directory) {
    theme.value =
        ThemeMode.values.asNameMap()[settings.get('theme')] ?? ThemeMode.system;
  }
  final theme = ValueNotifier(ThemeMode.system);
  void setTheme(ThemeMode mode) {
    settings.set('theme', mode.name);
    theme.value = mode;
  }

  final Database db;

  /// Null, gdy program ma tylko jedną bazę podaną wprost (testy).
  Databases? databases;

  /// Katalog roboczy programu (baza, kopie).
  final String directory;
  final ClientRepo clients;
  final PriceRepo prices;
  final QuoteRepo quotes;
  final ProtocolRepo protocols;
  final ShoppingRepo shopping;
  final SettingsRepo settings;
  final PhotoRepo photos;
  final VisitRepo visits;
  final BoardRepo boards;
  final PaymentRepo payments;
  final JobRepo jobs;
  final StockRepo stock;
  final Sync sync;

  /// Rośnie, gdy dane zmieniły się poza otwartym ekranem.
  final revision = ValueNotifier(0);
  final syncStatus = ValueNotifier('');
  bool _syncing = false, _again = false;
  bool syncProblem = false;
  int heldDeletes = 0;

  Future<void> syncNow({
    bool Function()? canApply,
    bool confirmDeletes = false,
  }) async {
    if (!sync.loggedIn) return;
    if (_syncing) {
      _again = true; // zmiana w trakcie: powtórzymy po zakończeniu
      return;
    }
    _syncing = true;
    syncStatus.value = 'Synchronizacja…';
    try {
      final r = await sync.run(
        canApply: canApply,
        confirmDeletes: confirmDeletes,
      );
      if (r == null) {
        syncStatus.value = '';
        return;
      }
      final d = DateTime.now();
      syncProblem = false;
      heldDeletes = r.held;
      syncStatus.value =
          '$r (${d.hour}:${d.minute.toString().padLeft(2, '0')})';
      if (r.received > 0 || r.conflicts > 0 || r.files > 0) revision.value++;
    } catch (e) {
      syncProblem = true;
      syncStatus.value = e is ApiException || e is FormatException
          ? 'Brak synchronizacji: ${describeError(e)}'
          : 'Brak połączenia: pracujesz na lokalnej kopii';
    } finally {
      _syncing = false;
      if (_again) {
        _again = false;
        await syncNow(canApply: canApply);
      }
    }
  }
}

String describeError(Object e) => switch (e) {
  ApiException() => e.message,
  FormatException() => e.message,
  _ => 'brak połączenia z serwerem',
};
