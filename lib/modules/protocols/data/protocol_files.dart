import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'package:obwod/modules/settings/data/settings.dart';

/// Logo i załączniki (skany uprawnień, świadectwa wzorcowania). Załączniki
/// zawierają dane osobowe, więc zostają na tym urządzeniu: bez synchronizacji.
class ProtocolFiles {
  ProtocolFiles(this.directory, [this.settings]);
  final String directory;

  /// Z ustawieniami logo idzie też na inne urządzenia.
  final SettingsRepo? settings;

  /// Więcej nie zmieści się w jednej zmianie na serwerze.
  static const logoLimit = 1400000;

  Directory get _attachments => Directory(p.join(directory, 'zalaczniki'));
  File get logo => File(p.join(directory, 'logo'));

  /// Skan świadectwa: kwalifikacji E albo D, wzorcowania miernika W.
  /// [person] to dopisek skanu dodatkowej osoby.
  File scan(String letter, [String person = '']) => File(
    p.join(
      directory,
      'swiadectwo-${letter.toLowerCase()}${person.isEmpty ? '' : '-$person'}',
    ),
  );

  Future<void> setScan(
    String letter,
    List<int> bytes, [
    String person = '',
  ]) async {
    _checkScan(bytes);
    await scan(letter, person).writeAsBytes(bytes);
  }

  /// Przenosi skan po zmianie nazwiska, numeru miernika albo osoby domyślnej.
  Future<void> moveScan(String letter, String from, String to) async {
    if (from == to) return;
    final old = scan(letter, from);
    final next = scan(letter, to);
    if (old.existsSync()) {
      await old.rename(next.path);
    } else if (next.existsSync()) {
      await next.delete();
    }
  }

  /// Zamienia miejscami skany dwóch osób albo mierników.
  Future<void> swapScans(String letter, String a, String b) async {
    await moveScan(letter, a, 'tymczasowy');
    await moveScan(letter, b, a);
    await moveScan(letter, 'tymczasowy', b);
  }

  static void _checkScan(List<int> bytes) {
    if (!isImage(bytes) && !isPdf(bytes)) {
      throw const FormatException('Wybierz zdjęcie JPG, PNG albo plik PDF.');
    }
  }

  static bool isPdf(List<int> b) =>
      b.length > 4 &&
      b[0] == 0x25 &&
      b[1] == 0x50 &&
      b[2] == 0x44 &&
      b[3] == 0x46;

  static bool isImage(List<int> b) =>
      b.length > 8 &&
      ((b[0] == 0xFF && b[1] == 0xD8) || (b[0] == 0x89 && b[1] == 0x50));

  List<File> list() => !_attachments.existsSync()
      ? []
      : (_attachments.listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path)));

  Future<void> add(String name, List<int> bytes) async {
    _checkScan(bytes);
    await _attachments.create(recursive: true);
    var file = File(p.join(_attachments.path, p.basename(name)));
    for (var i = 2; file.existsSync(); i++) {
      file = File(p.join(_attachments.path, '$i-${p.basename(name)}'));
    }
    await file.writeAsBytes(bytes);
  }

  Future<void> setLogo(List<int> bytes) async {
    if (!isImage(bytes))
      throw const FormatException('Wybierz zdjęcie JPG lub PNG.');
    if (bytes.length > logoLimit) {
      throw const FormatException(
        'Logo ma więcej niż 1,4 MB. Wybierz mniejszy obraz.',
      );
    }
    await logo.writeAsBytes(bytes);
    settings?.set(SettingsRepo.logo, base64Encode(bytes));
  }

  Future<void> removeLogo() async {
    if (logo.existsSync()) await logo.delete();
    settings?.set(SettingsRepo.logo, '');
  }

  /// Logo dodane w starszej wersji leży tylko w pliku.
  void shareLogo() {
    final s = settings;
    if (s == null || s.has(SettingsRepo.logo) || !logo.existsSync()) return;
    if (logo.lengthSync() > logoLimit) return;
    s.set(SettingsRepo.logo, base64Encode(logo.readAsBytesSync()));
  }

  /// Logo do pokazania: wspólne z ustawień albo z pliku na tym urządzeniu.
  Uint8List? logoNow() {
    final s = settings;
    if (s != null && s.has(SettingsRepo.logo)) {
      final stored = s.get(SettingsRepo.logo);
      try {
        return stored.isEmpty ? null : base64Decode(stored);
      } on FormatException {
        return null;
      }
    }
    return logo.existsSync() ? logo.readAsBytesSync() : null;
  }

  Future<Uint8List?> logoBytes() async => logoNow();

  /// [persons] to dopiski skanów osób (E, D) i miernika (W) z tego protokołu;
  /// bez dopisku bierze skan domyślny.
  Future<List<(String, Uint8List)>> read({
    Map<String, String> persons = const {},
  }) async => [
    for (final (letter, title) in const [
      ('E', 'Świadectwo kwalifikacji E'),
      ('D', 'Świadectwo kwalifikacji D'),
      ('W', 'Świadectwo wzorcowania'),
    ])
      if (scan(letter, persons[letter] ?? '') case final file
          when file.existsSync())
        (title, await file.readAsBytes()),
    for (final f in list())
      (p.basenameWithoutExtension(f.path), await f.readAsBytes()),
  ];
}
