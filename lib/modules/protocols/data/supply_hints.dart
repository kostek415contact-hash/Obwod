import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';

/// Podpowiedź do pola: wartość i skąd się wzięła.
typedef Hint = ({String value, String why});

/// Podpowiedzi do „Charakterystyki zasilania”, po kluczu pola. Nic się nie
/// wpisuje samo. Ze i Icc nie mają podpowiedzi: to odczyty z miernika.
Map<String, Hint> supplyHints(Protocol p, Iterable<Protocol> older) {
  final hints = <String, Hint>{};
  String value(String key) => p.forms['supply.$key'] ?? '';
  void add(String key, String text, String why) =>
      hints.putIfAbsent(key, () => (value: text, why: why));

  // poprzedni opis tego obiektu jest pewniejszy niż wyliczenie
  final last = earlier(
    p,
    older,
  ).where((o) => o.forms['supply'] != null).firstOrNull;
  if (last != null) {
    for (final key in const [
      'uziom',
      'zyly',
      'u',
      'typ',
      'in',
      'rcd',
      'drugie',
    ]) {
      if (last.forms['supply.$key'] case final v?) {
        add(key, v, 'z poprzedniego badania tego klienta');
      }
    }
  }

  final nets = p.usedNetworks;
  if (nets.every((n) => n.startsWith('TN'))) {
    add('uziom', 'dostawca energii', 'układ ${nets.join(', ')}');
  } else if (nets.every((n) => n == 'TT' || n == 'IT')) {
    add('uziom', 'uziom odbiorcy', 'układ ${nets.join(', ')}');
  }
  if (p.circuits.any((c) => c.phases == 3)) {
    add('zyly', 'AC 3-faz. 4-przew. (LLLN)', 'w protokole są punkty 3-fazowe');
  }
  final wires = value('zyly').isEmpty ? hints['zyly']?.value : value('zyly');
  if (wires != null && wires.contains('LLL')) {
    add('u', '400/230', 'zasilanie 3-fazowe');
  } else if (wires != null && wires.contains('1-faz')) {
    add('u', '230', 'zasilanie 1-fazowe');
  }
  add('f', '50', 'częstotliwość polskiej sieci');
  return hints;
}
