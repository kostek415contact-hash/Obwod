import 'dart:io';
import 'dart:math';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'package:obwod/modules/purchases/data/rows.dart';

/// Rozpoznawanie tekstu na telefonie; zdjęcie nie jest nigdzie wysyłane.
bool get canReadPhotos => Platform.isAndroid;

Future<List<String>> readRows(String path) async {
  final recognizer = TextRecognizer();
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    return textRows(result);
  } finally {
    await recognizer.close();
  }
}

/// Wiersze dokumentu z wyniku rozpoznawania.
List<String> textRows(RecognizedText result) => joinRows([
  for (final block in result.blocks)
    for (final line in block.lines) _piece(line),
]);

Piece _piece(TextLine line) {
  final c = line.cornerPoints;
  if (c.length < 4) {
    final r = line.boundingBox;
    return (
      text: line.text,
      x: r.left,
      y: r.center.dy,
      height: r.height,
      angle: 0,
    );
  }
  // rogi: lewy górny, prawy górny, prawy dolny, lewy dolny
  return (
    text: line.text,
    x: (c[0].x + c[3].x) / 2,
    y: (c[0].y + c[3].y) / 2,
    height: sqrt(pow(c[3].x - c[0].x, 2) + pow(c[3].y - c[0].y, 2)),
    angle: atan2(c[1].y - c[0].y, c[1].x - c[0].x),
  );
}
