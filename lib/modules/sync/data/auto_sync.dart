import 'dart:async';

import 'package:obwod/core/app.dart';

/// Tabele, których zmiana oznacza coś do wysłania.
const _watched = {
  'clients',
  'items',
  'quotes',
  'quote_lines',
  'protocols',
  'shopping',
  'photos',
  'visits',
  'boards',
  'payments',
  'jobs',
  'stock_moves',
};

/// Synchronizacja po każdej zmianie i co pewien czas.
class AutoSync {
  AutoSync(
    this.app, {
    required this.idle,
    this.delay = const Duration(seconds: 5),
    this.every = const Duration(minutes: 2),
  });
  final AppData app;

  /// false, gdy użytkownik coś edytuje: wtedy tylko wysyłamy.
  final bool Function() idle;
  final Duration delay, every;
  Timer? _timer, _debounce;
  StreamSubscription<Object?>? _changes;

  bool get enabled => app.sync.loggedIn && app.settings.get('sync.auto') != '0';

  void start() {
    _changes = app.db.updates
        .where((u) => _watched.contains(u.tableName))
        .listen((_) {
          if (!enabled) return;
          // czekamy, aż użytkownik skończy serię zmian
          _debounce?.cancel();
          _debounce = Timer(delay, _changed);
        });
    _timer = Timer.periodic(every, (_) => now());
  }

  /// Zapis pobranych danych też zmienia bazę: wtedy nie ma czego wysyłać.
  void _changed() {
    if (app.sync.hasPending()) now();
  }

  Future<void> now() async {
    if (enabled) await app.syncNow(canApply: idle);
  }

  /// Przed zejściem programu w tło: nie czekamy na koniec serii zmian.
  void flush() {
    if (_debounce?.isActive ?? false) {
      _debounce!.cancel();
      _changed();
    }
  }

  void stop() {
    _timer?.cancel();
    _debounce?.cancel();
    _changes?.cancel();
  }
}
