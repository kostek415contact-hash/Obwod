/// Jedna zmiana w wielu zaznaczonych punktach. Żadna nie kasuje odczytów.
library;

import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/shared.dart';

/// Ustawia zabezpieczenie; punktu z samym RCD to nie dotyczy.
void setProtection(Iterable<Circuit> points, String type, double amps) {
  for (final c in points) {
    if (rcdOnly(c)) continue;
    c
      ..type = type
      ..amps = amps;
  }
}

/// Wspólne dane wyłączników; null zostawia to, co było.
void setBreakers(
  Iterable<Circuit> points, {
  String? type,
  double? amps,
  String? maker,
  String? model,
}) {
  for (final c in points) {
    if (rcdOnly(c)) continue;
    if (type != null) c.type = type;
    if (amps != null) c.amps = amps;
    if (maker != null && maker != c.maker) {
      c
        ..maker = maker
        // model innego producenta nie pasuje
        ..breaker = '';
    }
    if (model != null) c.breaker = model;
  }
}

/// Ustawia różnicówkę ([ma] null: brak). Zwraca liczbę punktów pominiętych,
/// bo „brak” skasowałby wpisane w nich badanie.
int setRcd(Iterable<Circuit> points, int? ma, String type) {
  var skipped = 0;
  for (final c in points) {
    if (ma == null) {
      final read = c.rcdTime != null || c.rcdTrip != null || c.touch != null;
      if (rcdOnly(c) || (c.testsRcd && read)) {
        skipped++;
        continue;
      }
      c
        ..rcdMa = null
        ..rcdShared = false;
    } else {
      if (!c.hasRcd) c.rcdShared = true;
      c
        ..rcdMa = ma
        ..rcdType = type;
    }
  }
  return skipped;
}

void setPlace(Iterable<Circuit> points, String floor, String room) {
  for (final c in points) {
    c
      ..floor = floor
      ..room = room;
  }
}

/// Usuwa punkty; ich wspólne pomiary przejmują pozostałe.
void removePoints(Protocol p, List<Circuit> points) {
  for (final c in points) {
    handOver(p.circuits, c);
    p.circuits.remove(c);
  }
}
