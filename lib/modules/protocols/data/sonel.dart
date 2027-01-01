/// Odczyt plików `.val6` z pamięcią miernika Sonel (baza SQLite). Sprawdzone
/// na eksporcie z MPI-520.
library;

import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';

class SonelImport {
  SonelImport(
    this.circuits,
    this.measuredAt,
    this.serial,
    this.earth, {
    this.notes = const [],
  });

  /// Czego nie udało się wczytać.
  final List<String> notes;

  /// Po jednym obwodzie na komórkę pamięci (bank i numer pomiaru); badanie
  /// RCD z tej samej komórki co pętla albo izolacja ma osobny punkt.
  final List<Circuit> circuits;
  final DateTime? measuredAt;
  final String serial;

  /// Pomiary uziemienia: protokół nie ma na nie miejsca, więc tylko lista.
  final List<({String id, String name, String value})> earth;
}

/// „0.82 Ω”, „581 MΩ”, „>2.00 GΩ” jako liczba w jednostce podstawowej.
(double, bool)? _value(Object? raw) {
  final m = RegExp(r'^\s*(>)?\s*(-?\d+(?:[.,]\d+)?)\s*([mkMG])?')
      .firstMatch(raw?.toString() ?? '');
  if (m == null) return null;
  final factor = switch (m[3]) {
    'm' => 0.001,
    'k' => 1e3,
    'M' => 1e6,
    'G' => 1e9,
    _ => 1.0,
  };
  return (double.parse(m[2]!.replaceAll(',', '.')) * factor, m[1] != null);
}

double? _number(Object? raw) => _value(raw)?.$1;

/// Rezystancja izolacji w MΩ, tak jak wpisuje się ją w protokole.
String? _insulation(Object? raw) {
  final v = _value(raw);
  if (v == null) return null;
  return '${v.$2 ? '>' : ''}${formatNumber(v.$1 / 1e6)}';
}

int _testVoltage(Object? raw) {
  final v = _number(raw) ?? 500;
  return v > 750 ? 1000 : (v > 375 ? 500 : 250);
}

/// Godzina z miernika: „03.03.2025 11:01:00”.
DateTime? _time(Object? raw) {
  final m = RegExp(r'^(\d\d)\.(\d\d)\.(\d{4}) (\d\d):(\d\d)')
      .firstMatch(raw?.toString() ?? '');
  if (m == null) return null;
  final n = [for (var i = 1; i <= 5; i++) int.parse(m[i]!)];
  return DateTime(n[2], n[1], n[0], n[3], n[4]);
}

/// Rzuca [FormatException], gdy to nie jest plik z miernika.
SonelImport readSonel(String path) {
  Database? db;
  try {
    db = sqlite3.open(path, mode: OpenMode.readOnly);
    final tables = {
      for (final r in db.select(
        "SELECT name FROM sqlite_master WHERE type='table'",
      ))
        r['name'] as String,
    };
    if (!tables.contains('METERS')) {
      throw const FormatException('To nie jest plik z miernika (.val6).');
    }
    List<Row> read(String table) => tables.contains(table)
        ? db!.select('SELECT * FROM $table ORDER BY MIE_Lp')
        : [];

    final cells = <(int, int), Circuit>{};
    DateTime? first;
    Circuit cell(Row r, Object? time) {
      final bank = r['MIE_Bank'] as int, no = r['MIE_Cell'] as int;
      final t = _time(time);
      if (t != null && (first == null || t.isBefore(first!))) first = t;
      return cells.putIfAbsent(
        (bank, no),
        // ten sam pomiar ma ten sam znak, więc drugi import go nie powtórzy
        () => Circuit(
          id: 'mpi-$bank-$no-${t?.millisecondsSinceEpoch ?? 0}',
          name: 'Pomiar $bank/$no',
          rcdType: '',
        ),
      );
    }

    for (final (table, prefix) in [
      ('ZLPERCD', 'MIE_ZLPERCD'),
      ('ZLPE', 'MIE_ZLPE'),
    ]) {
      for (final r in read(table)) {
        cell(r, r['${prefix}_TIME']).zs = _number(r['${prefix}_ZLPE']);
      }
    }
    for (final r in read('RCD')) {
      final c = cell(r, r['MIE_RCD_TIME']);
      c.rcdMa = _plain(r['MIE_RCD_IDN'])?.round();
      c.selective = '${r['MIE_RCD_TYPE']}'.contains('S');
      // czas w ms i prąd w mA zostają w swoich jednostkach
      // próba prądem sinusoidalnym albo pulsującym
      c.rcdTime = _plain(
        r['MIE_RCD_ta1xSINplus'] ?? r['MIE_RCD_ta1xPULSEplus'],
      );
      c.rcdTrip = _plain(r['MIE_RCD_IaSINplus'] ?? r['MIE_RCD_IaPULSEplus']);
      c.touch = _number(r['MIE_RCD_UB']);
      final five = _plain(r['MIE_RCD_ta5xSINplus']);
      if (five != null) c.note = 'RCD przy 5×IΔn: ${formatNumber(five, 0)} ms';
    }
    for (final r in read('RISO_UNISCHOKO')) {
      final c = cell(r, r['MIE_RISO_TIME']);
      for (final (pair, key) in [
        ('L-N', 'RLN'),
        ('L-PE', 'RLPE'),
        ('N-PE', 'RNPE'),
      ]) {
        final value = _insulation(r['MIE_AUTOISO_${key}_RISO']);
        if (value != null) c.iso[pair] = value;
      }
      c.testVoltage = _testVoltage(r['MIE_AUTOISO_RLN_UISO']);
    }
    // pojedynczy pomiar izolacji: miernik nie zapisuje, między którymi żyłami
    for (final r in read('RISO')) {
      final c = cell(r, r['MIE_RISO_TIME']);
      final v = _value(r['MIE_RISO_RISO']);
      if (v != null) c.riso = v.$1 / 1e6;
      c.testVoltage = _testVoltage(r['MIE_RISO_UISO']);
    }
    // po pozostałych, żeby punkt zachował ten sam znak co przy starszym imporcie
    for (final r in read('ZLN')) {
      cell(r, r['MIE_ZLN_TIME']).zn = _number(r['MIE_ZLN_ZLN']);
    }
    final earth = [
      for (final r in read('RE'))
        if (_number(r['MIE_RE_RE']) case final value?)
          (
            id:
                're-${r['MIE_Bank']}-${r['MIE_Cell']}-'
                '${_time(r['MIE_RE_TIME'])?.millisecondsSinceEpoch ?? 0}',
            name: 'Pomiar ${r['MIE_Bank']}/${r['MIE_Cell']}',
            value: formatNumber(value),
          ),
    ];
    final meter = db.select('SELECT MIE_TextName FROM METERS');
    final serial = RegExp(r'SN: *([0-9A-Za-z]+)')
        .firstMatch(meter.isEmpty ? '' : '${meter.first['MIE_TextName']}')?[1];
    final keys = cells.keys.toList()
      ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    final circuits = <Circuit>[];
    for (final k in keys) {
      final c = cells[k]!;
      circuits.add(c);
      if (combinedRcd(c)) {
        circuits.add(splitRcd(c));
        c.noLoop = c.zs == null;
      } else if (c.hasRcd && c.zs == null) {
        c
          ..noLoop = true
          ..isoShared = true;
      }
    }
    return SonelImport(circuits, first, serial ?? '', earth);
  } on SqliteException {
    throw const FormatException('Nie da się odczytać pliku z miernika.');
  } on TypeError {
    throw const FormatException('Ten plik ma inny układ danych niż znany.');
  } finally {
    db?.close();
  }
}

/// Liczba bez przeliczania jednostek („24.4 mA” to 24,4).
double? _plain(Object? raw) => double.tryParse(
  RegExp(r'\d+(?:[.,]\d+)?')
          .firstMatch('${raw ?? ''}')?[0]
          ?.replaceAll(',', '.') ??
      '',
);
