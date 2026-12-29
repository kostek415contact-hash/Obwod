import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Magazyn kluczy systemu: Keystore na Androidzie, portfel (Secret Service)
/// na Linuksie, DPAPI na Windowsie.
abstract class SecretStore {
  Future<Map<String, String>> readAll();
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SystemSecretStore implements SecretStore {
  const SystemSecretStore([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;

  @override
  Future<Map<String, String>> readAll() => _storage.readAll();
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Sekrety wczytane raz przy starcie, dzięki czemu reszta programu czyta je
/// bez czekania. Bez działającego magazynu [available] jest fałszem i żeton
/// zostaje w bazie, jak dawniej.
class Secrets {
  Secrets.none() : _store = null;
  Secrets._(this._store, this._values);

  final SecretStore? _store;
  Map<String, String> _values = {};
  Future<void> _queue = Future.value();

  static Future<Secrets> load(
    SecretStore store, {
    // czas na odblokowanie portfela w okienku systemu
    Duration timeout = const Duration(seconds: 20),
  }) async {
    try {
      // próba zapisu: sam odczyt udaje się też przy zamkniętym portfelu
      await store.write('proba', '1').timeout(timeout);
      await store.delete('proba').timeout(timeout);
      final all = await store.readAll().timeout(timeout);
      return Secrets._(store, {...all});
    } catch (_) {
      return Secrets.none();
    }
  }

  bool get available => _store != null;
  String read(String key) => _values[key] ?? '';

  /// Pusta wartość kasuje. Zapisy idą po kolei; błąd wraca do wołającego.
  Future<void> write(String key, String value) {
    final store = _store;
    if (store == null) return Future.value();
    if (value.isEmpty) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    final next = _queue.then(
      (_) => value.isEmpty ? store.delete(key) : store.write(key, value),
    );
    _queue = next.catchError((_) {});
    return next;
  }

  /// Po zapisaniu wszystkiego, co czeka.
  Future<void> get done => _queue;
}
