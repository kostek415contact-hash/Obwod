import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';

/// Pomiar jednego uziomu. Leży w [Protocol.forms] pod „earth.row.<id>.<pole>”,
/// więc przy synchronizacji łączy się pole po polu.
class EarthRow {
  EarthRow(this.p, this.id);
  final Protocol p;
  final String id;

  static const prefix = 'earth.row.';

  String get(String field) => p.forms['$prefix$id.$field'] ?? '';
  void set(String field, String value) => value.isEmpty
      ? p.forms.remove('$prefix$id.$field')
      : p.forms['$prefix$id.$field'] = value;

  String get name => get('name');

  /// Rezystancja po poprawce sezonowej: R = RE × Kp.
  double? get corrected {
    final re = parseNumber(get('r'));
    final kp = parseNumber(get('kp'));
    return re == null || kp == null || re < 0 || kp <= 0 ? null : re * kp;
  }

  Verdict get verdict {
    final r = corrected;
    final required = parseNumber(get('ra'));
    if (r == null || required == null) return Verdict.incomplete;
    return r <= required ? Verdict.ok : Verdict.fail;
  }
}

/// Uziomy w kolejności dodania.
List<EarthRow> earthRows(Protocol p) {
  final ids = <String>{
    for (final key in p.forms.keys)
      if (key.startsWith(EarthRow.prefix))
        key.substring(EarthRow.prefix.length).split('.').first,
  };
  final rows = [for (final id in ids) EarthRow(p, id)];
  int order(EarthRow r) => int.tryParse(r.get('n')) ?? 0;
  return rows..sort((a, b) {
    final by = order(a) - order(b);
    return by != 0 ? by : a.id.compareTo(b.id);
  });
}

/// Nowy wiersz: Kp i wartość wymagana jak w poprzednim, odczyt pusty.
EarthRow addEarthRow(Protocol p, String id) {
  final last = earthRows(p).lastOrNull;
  final row = EarthRow(p, id)
    ..set('n', '${(int.tryParse(last?.get('n') ?? '') ?? 0) + 1}')
    ..set('kp', last?.get('kp') ?? '')
    ..set('ra', last?.get('ra') ?? '');
  return row;
}
