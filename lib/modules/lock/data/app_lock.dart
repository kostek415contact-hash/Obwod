import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:path/path.dart' as p;

const _rounds = 60000;

/// PIN do otwierania programu (i odcisk palca na telefonie). Działa bez sieci.
/// Chroni otwarty program, nie szyfruje bazy. Jeden na urządzenie.
class AppLock {
  AppLock(String directory, {DateTime Function()? clock})
    : _file = File(p.join(directory, 'blokada.json')),
      _clock = clock ?? DateTime.now {
    _load();
  }

  /// PIN ustawiony w Ustawieniach musi od razu widzieć blokada całego
  /// programu, więc stan czytamy z pliku przy każdym pytaniu.
  void _load() {
    try {
      _data = jsonDecode(_file.readAsStringSync()) as Map<String, dynamic>;
    } on Exception {
      _data = {};
    }
  }

  final File _file;
  final DateTime Function() _clock;
  late Map<String, dynamic> _data;

  bool get enabled {
    _load();
    return _data['hash'] is String;
  }

  bool get fingerprint {
    _load();
    return _data['odcisk'] == true;
  }

  set fingerprint(bool value) {
    _load();
    _data['odcisk'] = value;
    _save();
  }

  void _save() {
    _file.parent.createSync(recursive: true);
    _file.writeAsStringSync(jsonEncode(_data), flush: true);
  }

  Future<void> setPin(String pin) async {
    final random = Random.secure();
    final salt = base64Encode([
      for (var i = 0; i < 16; i++) random.nextInt(256),
    ]);
    final hash = await _hashAway(pin, salt);
    _data = {'salt': salt, 'hash': hash, 'odcisk': fingerprint};
    _save();
  }

  void disable() {
    _data = {};
    if (_file.existsSync()) _file.deleteSync();
  }

  /// Ile trzeba jeszcze czekać po serii pomyłek.
  Duration get wait {
    _load();
    final until = DateTime.tryParse(_data['czekaj'] as String? ?? '');
    final left = until?.difference(_clock()) ?? Duration.zero;
    return left.isNegative ? Duration.zero : left;
  }

  Future<bool> check(String pin) async {
    if (!enabled) return true;
    if (wait > Duration.zero) return false;
    final ok = await _hashAway(pin, _data['salt'] as String) == _data['hash'];
    final tries = ok ? 0 : (_data['proby'] as int? ?? 0) + 1;
    _data['proby'] = tries;
    _data.remove('czekaj');
    // od piątej pomyłki: 30 s, potem coraz dłużej, najwyżej 15 minut
    if (tries >= 5) {
      final seconds = min(900, 30 * (1 << min(tries - 5, 5)));
      _data['czekaj'] = _clock()
          .add(Duration(seconds: seconds))
          .toIso8601String();
    }
    _save();
    return ok;
  }

  void passed() {
    _load();
    _data
      ..['proby'] = 0
      ..remove('czekaj');
    _save();
  }
}

/// Liczenie trwa chwilę, więc poza wątkiem ekranu.
Future<String> _hashAway(String pin, String salt) =>
    Isolate.run(() => _hash(pin, salt));

/// PBKDF2 (jeden blok) z HMAC-SHA256.
String _hash(String pin, String salt) {
  final mac = Hmac(sha256, utf8.encode(pin));
  var u = mac.convert([...base64Decode(salt), 0, 0, 0, 1]).bytes;
  final out = [...u];
  for (var i = 1; i < _rounds; i++) {
    u = mac.convert(u).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= u[j];
    }
  }
  return base64Encode(out);
}

/// Odcisk palca (lub twarz) przez system; tylko Android.
class Fingerprint {
  const Fingerprint();

  Future<bool> get available async {
    if (!Platform.isAndroid) return false;
    try {
      return (await LocalAuthAndroid().getEnrolledBiometrics()).isNotEmpty;
    } on Exception {
      return false;
    }
  }

  Future<bool> ask() async {
    try {
      return await LocalAuthAndroid().authenticate(
        localizedReason: 'Otwórz Obwód',
        authMessages: const [],
        options: const AuthenticationOptions(biometricOnly: true),
      );
    } on PlatformException {
      return false;
    } on Exception {
      return false;
    }
  }
}
