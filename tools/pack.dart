// Wywoływane przez GitHub Actions: dart run tools/pack.dart <bundle> <nazwa>
// Tworzy <nazwa>.manifest i <nazwa>.pack dla aktualizacji różnicowej.
import 'dart:io';

import 'package:obwod/modules/updates/data/delta.dart';

void main(List<String> args) {
  final (manifest, pack) = buildPack(Directory(args[0]));
  File('${args[1]}.manifest').writeAsStringSync(manifest);
  File('${args[1]}.pack').writeAsBytesSync(pack);
}
