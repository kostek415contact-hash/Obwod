import 'dart:async';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/sync/data/live.dart';

/// Tabele, których zmiana oznacza coś do wysłania, i rodzaj rekordu z każdej.
const _watched = {
  'clients': 'client',
  'items': 'item',
  'quotes': 'quote',
  'quote_lines': 'quote',
  'protocols': 'protocol',
  'shopping': 'shopping',
  'photos': 'photo',
  'visits': 'visit',
  'boards': 'board',
  'payments': 'payment',
  'jobs': 'job',
  'stock_moves': 'stock',
  'presets': 'preset',
  'settings': 'company',
};

/// Synchronizacja po każdej zmianie, po sygnale z serwera i co pewien czas.
class AutoSync {
  AutoSync(
    this.app, {
    required this.idle,
    this.delay = const Duration(seconds: 2),
    this.every = const Duration(minutes: 1),
    this.check = const Duration(seconds: 3),
  });
  final AppData app;

  /// false, gdy użytkownik coś edytuje: wtedy tylko wysyłamy.
  final bool Function() idle;
  final Duration delay, every, check;
  Timer? _timer, _ticker, _debounce, _remote;
  StreamSubscription<Object?>? _changes;
  LiveUpdates? _live;

  /// Rodzaje zmienione od ostatniego sprawdzenia: tylko je trzeba porównać.
  final _dirty = <String>{};

  bool get enabled => app.sync.loggedIn && app.settings.get('sync.auto') != '0';

  void start() {
    // to, co zmieniono tuż przed zamknięciem programu
    app.sync.capture();
    _changes = app.db.updates
        .where((u) => _watched.containsKey(u.tableName))
        .listen((u) {
          _dirty.add(_watched[u.tableName]!);
          // czekamy, aż użytkownik skończy serię zmian
          _debounce?.cancel();
          _debounce = Timer(delay, _changed);
        });
    _timer = Timer.periodic(every, (_) => now());
    _ticker = Timer.periodic(check, (_) => _tick());
    _connect();
  }

  void _tick() {
    _connect();
    // odłożone zmiany z serwera wchodzą od razu po zamknięciu edycji
    if (app.syncWaiting && idle()) now();
  }

  /// Stałe połączenie zgodne z ustawieniami: logowanie i wyłącznik mogą się
  /// zmienić w trakcie pracy.
  void _connect() {
    if (_live?.server == app.sync.server && enabled) return;
    _live?.stop();
    _live = null;
    if (!enabled) return;
    _live = LiveUpdates(app.sync.server, () => app.sync.token, () {
      _remote?.cancel();
      _remote = Timer(const Duration(milliseconds: 700), now);
    })..start();
  }

  /// Po powrocie z tła stare połączenie bywa martwe.
  void resume() {
    _live?.stop();
    _live = null;
    _connect();
    now();
  }

  /// Zapis pobranych danych też zmienia bazę: wtedy nie ma czego wysyłać.
  void _changed() {
    final changed = {..._dirty};
    _dirty.clear();
    // także bez sieci i przy wyłączonej synchronizacji: liczy się chwila zmiany
    final made = app.sync.capture(changed);
    // także decyzje „Jest dobrze” i „Przywróć”, zapisane już jako zmiany
    if (enabled &&
        (made > 0 ||
            app.sync.waitingCount > 0 ||
            (!app.sync.joined && app.sync.hasPending(changed)))) {
      now();
    }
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
    _live?.stop();
    _live = null;
    _timer?.cancel();
    _ticker?.cancel();
    _debounce?.cancel();
    _remote?.cancel();
    _changes?.cancel();
  }
}
