import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/rows.dart';

/// Sposób wykonania uziomu.
const electrodes = {
  'poziomy': 'poziomy (bednarka, otok), 0,6–1 m',
  'pionowy': 'pionowy 2,5–5 m',
  'gleboki': 'pionowy ponad 5 m',
  'fundamentowy': 'fundamentowy',
  'mieszany': 'mieszany',
};

/// Stan gruntu w czasie pomiaru.
const soils = {'suchy': 'suchy', 'wilgotny': 'wilgotny', 'mokry': 'mokry'};

/// Współczynniki sezonowych zmian rezystywności gruntu z literatury (za
/// K. Wołkowińskim). Dla uziomu fundamentowego i mieszanego tablica nie daje
/// wartości.
const _kp = {
  'poziomy': {'suchy': '1,4', 'wilgotny': '2,2', 'mokry': '3,0'},
  'pionowy': {'suchy': '1,2', 'wilgotny': '1,6', 'mokry': '2,0'},
  'gleboki': {'suchy': '1,1', 'wilgotny': '1,2', 'mokry': '1,3'},
};

String tableKp(String electrode, String soil) => _kp[electrode]?[soil] ?? '';

class EarthRow extends MeasureRow {
  EarthRow(Protocol p, String id) : super(p, 'earth', id);

  /// Kp wpisany ręcznie wygrywa z tablicą.
  String get kp => get('kp').isNotEmpty
      ? get('kp')
      : tableKp(
          asHorizontal ? 'poziomy' : get('typ'),
          p.forms['earth.soil'] ?? '',
        );

  /// Uziom fundamentowy, dla którego przyjęto Kp jak dla poziomego. To wybór
  /// wykonującego pomiar, nie wartość z tablicy.
  bool get asHorizontal => get('typ') == 'fundamentowy' && get('jak') == '1';

  /// Rezystancja po poprawce sezonowej: R = RE × Kp.
  double? get corrected {
    final re = parseNumber(get('r'));
    final factor = parseNumber(kp);
    return re == null || factor == null || re < 0 || factor <= 0
        ? null
        : re * factor;
  }

  @override
  Verdict get verdict {
    final r = corrected;
    final required = parseNumber(get('ra'));
    if (r == null || required == null) return Verdict.incomplete;
    return r <= required ? Verdict.ok : Verdict.fail;
  }
}

List<EarthRow> earthRows(Protocol p) => [
  for (final id in rowIds(p, 'earth')) EarthRow(p, id),
];

/// Nowy wiersz: rodzaj, Kp i wartość wymagana jak w poprzednim, odczyt pusty.
EarthRow addEarthRow(Protocol p, String id) {
  final last = earthRows(p).lastOrNull;
  return EarthRow(p, id)
    ..set('n', nextOrder(p, 'earth'))
    ..set('typ', last?.get('typ') ?? '')
    ..set('kp', last?.get('kp') ?? '')
    ..set('jak', last?.get('jak') ?? '')
    ..set('ra', last?.get('ra') ?? '');
}
