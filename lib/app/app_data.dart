import 'package:flutter/material.dart' show ValueNotifier;
import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/secrets.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/modules/boards/data/boards.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/clients/data/visits.dart';
import 'package:obwod/app/databases.dart';
import 'package:obwod/modules/jobs/data/jobs.dart';
import 'package:obwod/modules/payments/data/payments.dart';
import 'package:obwod/modules/photos/data/photos.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/preset_store.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/settings/data/settings.dart';
import 'package:obwod/modules/shopping/data/shopping.dart';
import 'package:obwod/modules/stock/data/stock.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/sync.dart';
import 'package:obwod/modules/users/data/access.dart';
import 'package:obwod/core/ui/theme.dart';

class AppData {
  AppData(this.db, this.directory, {Secrets? secrets})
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
      sync = Sync(db, directory, secrets) {
    importPresets(db);
    // logo ze starszej wersji: zmienia je tylko właściciel
    if (sync.role.isEmpty || sync.role == 'owner') {
      ProtocolFiles(directory, settings).shareLogo();
    }
    clients.scope = quotes.scope = protocols.scope = _mine;
    clients.added = (id) => settings.set(
      'mine.clients',
      [
        ...settings.get('mine.clients').split(','),
        id,
      ].where((s) => s.isNotEmpty).join(','),
    );
    look.value = Look.decode(settings.get('theme'));
  }
  Access get access => sync.access;

  Set<String>? _mine() => !access.onlyMine
      ? null
      : {
          ...settings.get('mine.clients').split(','),
          for (final j in jobs.all())
            if (j.worker == sync.email && j.clientId != null) j.clientId!,
        };
  final look = ValueNotifier(const Look(system: true));
  void setLook(Look value) {
    settings.set('theme', value.encode());
    look.value = value;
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

  /// Serwer ma zmiany, ale czekają, aż użytkownik zamknie to, co edytuje.
  bool syncWaiting = false;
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
    String rights() => [
      for (final k in ['role', 'perms', 'canPrices', 'canDelete'])
        settings.get('sync.$k'),
    ].join('|');
    final before = rights();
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
      settings.set('sync.lastOk', d.toIso8601String());
      syncProblem = false;
      syncWaiting = r.deferred;
      heldDeletes = r.held;
      syncStatus.value =
          '$r (${d.hour}:${d.minute.toString().padLeft(2, '0')})';
      // zmiana uprawnień też zmienia to, co widać
      if (r.received > 0 ||
          r.conflicts > 0 ||
          r.files > 0 ||
          rights() != before) {
        revision.value++;
      }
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
