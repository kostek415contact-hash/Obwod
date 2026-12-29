import 'dart:typed_data';

import 'package:printing/printing.dart';

import 'package:obwod/modules/protocols/data/protocol_files.dart';

/// Załączniki PDF zamienia na obrazy stron, bo do protokołu trafiają tylko
/// obrazy. Zdjęcia przechodzą bez zmian.
Future<List<(String, Uint8List)>> expandPdfs(
  List<(String, Uint8List)> files,
) async {
  final out = <(String, Uint8List)>[];
  for (final (name, bytes) in files) {
    if (!ProtocolFiles.isPdf(bytes)) {
      out.add((name, bytes));
      continue;
    }
    final pages = <Uint8List>[];
    try {
      await for (final page in Printing.raster(bytes, dpi: 150)) {
        pages.add(await page.toPng());
      }
    } catch (_) {
      pages.clear();
    }
    if (pages.isEmpty) {
      throw FormatException('Nie udało się odczytać PDF: $name');
    }
    for (final (i, page) in pages.indexed) {
      out.add((
        pages.length > 1 ? '$name (${i + 1}/${pages.length})' : name,
        page,
      ));
    }
  }
  return out;
}
