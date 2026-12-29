import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Logo i załączniki (skany uprawnień, świadectwa wzorcowania). Zawierają
/// dane osobowe, więc zostają na tym urządzeniu: bez synchronizacji.
class ProtocolFiles {
  ProtocolFiles(this.directory);
  final String directory;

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
    await logo.writeAsBytes(bytes);
  }

  Future<Uint8List?> logoBytes() async =>
      logo.existsSync() ? logo.readAsBytes() : null;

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
