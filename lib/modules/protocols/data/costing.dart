import 'package:obwod/modules/protocols/data/earth.dart';
import 'package:obwod/modules/protocols/data/forms.dart';
import 'package:obwod/modules/protocols/data/rows.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';

/// Pozycja do wyceny pomiarów: [key] pamięta powiązanie z cennikiem.
typedef Work = ({String key, String name, String unit, int count});

/// Liczy tylko to, co naprawdę zmierzone (jest przynajmniej jeden wynik).
List<Work> measuredWorks(Protocol p) {
  final points = p.circuits;
  final loop = points.where((c) => c.zs != null);
  final iso = points.where(
    (c) => !c.isoShared && (c.riso != null || c.iso.values.any((v) => v != '')),
  );
  int rows(String survey) => p.forms[survey] == null
      ? 0
      : switch (survey) {
          'earth' => earthRows(p).where((r) => r.get('r').isNotEmpty).length,
          _ => tableRows(
            p,
            survey,
          ).cast<InsulationRow>().where((r) => r.weakest.isNotEmpty).length,
        };
  Work w(String key, String name, int count, [String unit = 'pkt']) =>
      (key: key, name: name, unit: unit, count: count);
  return [
    w(
      'loop1',
      'Pomiar pętli zwarcia, punkt 1-fazowy',
      loop.where((c) => c.phases == 1).length,
    ),
    w(
      'loop3',
      'Pomiar pętli zwarcia, punkt 3-fazowy',
      loop.where((c) => c.phases != 1).length,
    ),
    w(
      'rcd',
      'Badanie wyłącznika różnicowoprądowego',
      points
          .where((c) => c.testsRcd && (c.rcdTime != null || c.rcdTrip != null))
          .length,
      'szt.',
    ),
    w(
      'iso1',
      'Pomiar izolacji obwodu 1-fazowego',
      iso.where((c) => c.phases == 1).length,
      'szt.',
    ),
    w(
      'iso3',
      'Pomiar izolacji obwodu 3-fazowego',
      iso.where((c) => c.phases != 1).length,
      'szt.',
    ),
    w(
      'pe',
      'Pomiar ciągłości przewodu ochronnego',
      points.where((c) => c.pe != null).length,
    ),
    w('earth', 'Pomiar uziomu', rows('earth'), 'szt.'),
    w('cables', 'Pomiar izolacji kabla', rows('cables'), 'szt.'),
    w('motors', 'Pomiar izolacji silnika', rows('motors'), 'szt.'),
    w('switches', 'Pomiar izolacji aparatu', rows('switches'), 'szt.'),
    w(
      'transformers',
      'Pomiar izolacji transformatora',
      rows('transformers'),
      'szt.',
    ),
  ].where((w) => w.count > 0).toList();
}

/// Opracowanie dokumentu: jedna pozycja na protokół.
const Work paperwork = (
  key: 'paper',
  name: 'Opracowanie protokołu z pomiarów',
  unit: 'szt.',
  count: 1,
);
