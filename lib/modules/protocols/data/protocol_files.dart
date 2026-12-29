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
    if (!isImage(bytes)) {
      throw const FormatException('Wybierz zdjęcie JPG lub PNG.');
    }
    await scan(letter, person).writeAsBytes(bytes);
  }

  static bool isImage(List<int> b) =>
      b.length > 8 &&
      ((b[0] == 0xFF && b[1] == 0xD8) || (b[0] == 0x89 && b[1] == 0x50));

  List<File> list() => !_attachments.existsSync()
      ? []
      : (_attachments.listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path)));

  Future<void> add(String name, List<int> bytes) async {
    if (!isImage(bytes))
      throw const FormatException('Wybierz zdjęcie JPG lub PNG.');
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

  /// [persons] to dopiski skanów osób z tego protokołu, po literze; bez
  /// [meterScan] świadectwo wzorcowania dotyczy innego miernika.
  Future<List<(String, Uint8List)>> read({
    Map<String, String> persons = const {},
    bool meterScan = true,
  }) async => [
    for (final letter in ['E', 'D'])
      if (scan(letter, persons[letter] ?? '') case final file
          when file.existsSync())
        ('Świadectwo kwalifikacji $letter', await file.readAsBytes()),
    if (meterScan && scan('W').existsSync())
      ('Świadectwo wzorcowania', await scan('W').readAsBytes()),
    for (final f in list())
      (p.basenameWithoutExtension(f.path), await f.readAsBytes()),
  ];
}
