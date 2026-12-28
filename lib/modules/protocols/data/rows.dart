import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';

/// Wiersz tabeli pomiarów dodanej do protokołu. Leży w [Protocol.forms] pod
/// „<badanie>.row.<id>.<pole>”, więc przy synchronizacji łączy się pole po polu.
abstract class MeasureRow {
  MeasureRow(this.p, this.survey, this.id);
  final Protocol p;
  final String survey, id;

  static String prefix(String survey) => '$survey.row.';
  String key(String field) => '${prefix(survey)}$id.$field';

  String get(String field) => p.forms[key(field)] ?? '';
  void set(String field, String value) =>
      value.isEmpty ? p.forms.remove(key(field)) : p.forms[key(field)] = value;

  String get name => get('name');

  Verdict get verdict;

  void remove() =>
      p.forms.removeWhere((k, _) => k.startsWith('${prefix(survey)}$id.'));
}

/// Identyfikatory wierszy w kolejności dodania.
List<String> rowIds(Protocol p, String survey) {
  final prefix = MeasureRow.prefix(survey);
  final ids = <String>{
    for (final key in p.forms.keys)
      if (key.startsWith(prefix)) key.substring(prefix.length).split('.').first,
  };
  int order(String id) => int.tryParse(p.forms['$prefix$id.n'] ?? '') ?? 0;
  return ids.toList()..sort((a, b) {
    final by = order(a) - order(b);
    return by != 0 ? by : a.compareTo(b);
  });
}

/// Następny numer porządkowy.
String nextOrder(Protocol p, String survey) {
  final last = rowIds(p, survey).lastOrNull;
  final n = int.tryParse(p.forms['${MeasureRow.prefix(survey)}$last.n'] ?? '');
  return '${(n ?? 0) + 1}';
}
