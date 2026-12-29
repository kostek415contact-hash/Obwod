import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/core/data/cache.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Data wpisana ręcznie: „05.03.2031”, „5-3-2031” albo „2031-03-05”.
DateTime? parseDay(String text) {
  final t = text.trim();
  int y, m, d;
  if (RegExp(r'^(\d{4})-(\d\d?)-(\d\d?)').firstMatch(t) case final iso?) {
    (y, m, d) = (int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
  } else if (RegExp(r'^(\d\d?)[./-](\d\d?)[./-](\d{4})').firstMatch(t)
      case final pl?) {
    (d, m, y) = (int.parse(pl[1]!), int.parse(pl[2]!), int.parse(pl[3]!));
  } else {
    return null;
  }
  final date = DateTime(y, m, d);
  // 31.02 nie może po cichu stać się marcem
  return date.month == m && date.day == d ? date : null;
}

class Reminder {
  Reminder(this.protocol, this.due, this.days);
  final Protocol protocol;
  final DateTime due;

  /// Dni do terminu; ujemne, gdy minął.
  final int days;

  String get label {
    if (days == 0) return 'termin dzisiaj';
    final count = days.abs() == 1 ? '1 dzień' : '${days.abs()} dni';
    return days < 0 ? 'po terminie o $count' : 'za $count';
  }
}

/// Przeglądy po terminie i na najbliższe [ahead] dni. Liczy się najnowszy
/// protokół klienta dla danego adresu, więc nowe badanie zamyka przypomnienie.
List<Reminder> reminders(
  Iterable<Protocol> protocols, {
  DateTime? today,
  int ahead = 60,
}) {
  final latest = <String, Protocol>{};
  for (final p in protocols) {
    final key =
        '${p.clientId ?? p.title}|${p.place.toLowerCase().replaceAll(RegExp(r'\s+'), ' ')}';
    final other = latest[key];
    if (other == null || p.createdAt > other.createdAt) latest[key] = p;
  }
  final now = today ?? DateTime.now();
  // w UTC, żeby zmiana czasu nie gubiła dnia
  final from = DateTime.utc(now.year, now.month, now.day);
  return [
    for (final p in latest.values)
      if (parseDay(p.nextDate) case final due?)
        Reminder(
          p,
          due,
          DateTime.utc(due.year, due.month, due.day).difference(from).inDays,
        ),
  ].where((r) => r.days <= ahead).toList()..sort((a, b) => a.days - b.days);
}

/// Liczba przypomnień na znaczku w menu, bez czytania protokołów od nowa
/// przy każdym przerysowaniu.
int dueCount(Database db, ProtocolRepo protocols) {
  final today = DateTime.now().toIso8601String().substring(0, 10);
  return memo(db, 'due:$today', () => reminders(protocols.peek()).length);
}
