/// Odczyt punktów z protokołu Sonel PE6 (`.pe6`, baza SQLite). Układ
/// sprawdzony na prawdziwym pliku dla pętli zwarcia i izolacji; RCD i
/// ciągłość według opisu kolumn zapisanego w tym pliku.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:obwod/modules/protocols/data/pe6_header.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Wiersz tabeli z „Innych pomiarów”: badanie, stały znak i pola.
typedef Pe6Row = ({String survey, String id, Map<String, String> fields});

/// Nazwy tabel PE6 bez własnego odpowiednika w programie.
const pe6TableNames = {
  'TableR02': 'Ochrona: układ TT/IT',
  'TableR03': 'Ochrona: wyłącznik RCD i pętla',
  'TableR09': 'Rezystancja przewodów',
  'TableR12': 'Urządzenia elektryczne',
  'TableR17': 'Rezystancja ścian i podłóg',
  'TableR26': 'Rezystywność gruntu',
  'TableR28': 'Urządzenia przeciwpożarowe',
  'TableR32': 'Moduły PV: izolacja',
  'TableR33': 'Moduły PV: prąd zwarcia',
  'TableR34': 'Moduły PV: napięcie',
  'TableR35': 'Inwerter PV',
  'TableR37': 'Badanie RCD z wykresem',
};

/// Nazwy kolumn zapisane w samym pliku.
Map<String, String> _labels(Database db, Set<String> tables, String table) {
  if (!tables.contains('Settings')) return const {};
  return {
    for (final r in db.select(
      'SELECT SET_Key, SET_Value FROM Settings WHERE SET_Key LIKE ?',
      ['$table.TAB_%.text'],
    ))
      (r['SET_Key'] as String).split('.')[1]: '${r['SET_Value'] ?? ''}'
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
  };
}

/// Kolumny porządkowe, których nie pokazujemy wśród wartości.
const _service = {
  'TAB_TreID', 'TAB_RowTyp', 'TAB_Index', 'TAB_ImportFrom', 'TAB_Name', //
  'TAB_NameID', 'TAB_Symbol', 'TAB_Warnings', 'TAB_Evaluate', //
  'TAB_User1', 'TAB_User2', 'TAB_User3', 'TAB_FuseSetup',
};

class Pe6Import {
  Pe6Import(
    this.circuits,
    this.skipped, {
    this.forms = const {},
    this.unrated = 0,
    this.rows = const [],
    this.header,
  });

  /// Dane protokołu, klient, osoby i miernik.
  final Pe6Header? header;

  /// Wiersze „Innych pomiarów”.
  final List<Pe6Row> rows;

  /// Oględziny w postaci pól protokołu.
  final Map<String, String> forms;

  /// Pozycje oględzin z oceną, której program nie rozumie.
  final int unrated;
  final List<Circuit> circuits;

  /// Tabele z wierszami, których nie wczytujemy: nazwa i liczba wierszy.
  final Map<String, int> skipped;
}

const _loop = 'TableR01';
const _rcd = 'TableR05';
const _continuity = 'TableR06';

/// Uziemienia: instalacji i odgromowe.
const _earth = ['TableR10', 'TableR30'];

/// Początki pytań z załączników 7 w PE6 i nasze pozycje oględzin.
const _visual = {
  'Sposób ochrony przed porażeniem': 'ochrona',
  'Występowanie przegród ogniowych': 'pozar',
  'Dobór przewodów z uwagi': 'przewody',
  'Dobór i nastawienie urządzeń': 'aparaty',
  'Dobór, lokalizacja i montaż ochrony przeciwprzepięciowej': 'spd',
  'Występowanie i prawidłowe umieszczenie': 'odlaczanie',
  'Dobór urządzeń i środków ochrony': 'wplywy',
  'Prawidłowe oznaczenie przewodów neutralnych': 'barwy',
  'Występowanie schematów': 'schematy',
  'Oznaczenie obwodów': 'opisy',
  'Poprawność połączeń': 'polaczenia',
  'Występowanie i ciągłość przewodów ochronnych': 'pe',
  'Dostępność urządzeń': 'dostep',
  'Zastosowane środki ochrony przed zakłóceniami': 'emc',
  'Uziemienie części przewodzących': 'uziemienie',
  'Dobór i montaż systemów kablowych': 'trasy',
};

/// Kod 1 to ocena pozytywna: tak samo PE6 zapisuje wiersze z dobrym wynikiem.
/// Innych kodów nie zgadujemy.
(Map<String, String>, int) _inspection(Database db, Set<String> tables) {
  if (!tables.contains('SettingShortTable')) return (const {}, 0);
  final codes = <String, Set<String>>{};
  final notes = <String, String>{};
  for (final r in db.select(
    'SELECT SET_Value1, SET_Value2, SET_Value3 FROM SettingShortTable '
    "WHERE SET_Key LIKE 'ZALACZNIK.Zalacznik7.%.Table_A'",
  )) {
    final question = '${r['SET_Value1'] ?? ''}'.trim();
    final key = _visual.entries
        .where((e) => question.startsWith(e.key))
        .firstOrNull
        ?.value;
    if (key == null) continue;
    codes.putIfAbsent(key, () => {}).add('${r['SET_Value2'] ?? ''}'.trim());
    final note = '${r['SET_Value3'] ?? ''}'.trim();
    if (note.isNotEmpty && note != 'Brak') notes[key] = note;
  }
  final forms = <String, String>{};
  var unrated = 0;
  for (final e in codes.entries) {
    if (e.value.length == 1 && e.value.single == '1') {
      forms['visual.${e.key}'] = 'C';
    } else {
      unrated++;
    }
    if (notes[e.key] case final note?) forms['visual.${e.key}.n'] = note;
  }
  if (codes.isNotEmpty) forms['visual'] = '1';
  return (forms, unrated);
}

const _insulation = [
  'TableR07',
  'TableR08',
  'TableR18',
  'TableR20',
  'TableR21',
];

String _text(Map<String, Object?> r, String column) =>
    '${r['TAB_$column'] ?? ''}'.trim();

double? _number(Map<String, Object?> r, String column) =>
    parseNumber(_text(r, column));

/// Izolacja jest w omach („>2000000000”), protokół ma ją w MΩ.
String? _megaohms(Map<String, Object?> r, String column) {
  final raw = _text(r, column);
  final over = raw.startsWith('>');
  final ohms = parseNumber(over ? raw.substring(1) : raw);
  if (ohms == null) return null;
  return '${over ? '>' : ''}${formatNumber(ohms / 1e6)}';
}

/// Rzuca [FormatException], gdy to nie jest plik Sonel PE6.
Pe6Import readPe6(String path) {
  Database? db;
  try {
    db = sqlite3.open(path, mode: OpenMode.readOnly);
    final tables = {
      for (final r in db.select(
        "SELECT name FROM sqlite_master WHERE type='table'",
      ))
        r['name'] as String,
    };
    final data = [
      for (final t in tables)
        if (RegExp(r'^Table[A-Za-z0-9_]+$').hasMatch(t)) t,
    ];
    if (!tables.contains('Tree') || data.isEmpty) {
      throw const FormatException('To nie jest plik Sonel PE6 (.pe6).');
    }
    final tree = {
      for (final r in db.select('SELECT * FROM Tree'))
        r['TREk_1_ID'] as int: (
          parent: r['TRE_Parent'] as int? ?? 0,
          name: '${r['TRE_Name'] ?? ''}'.trim(),
        ),
    };

    /// Nazwy od korzenia drzewa do węzła z tabelą.
    List<String> place(int id) {
      final names = <String>[];
      final seen = <int>{};
      for (
        var at = id;
        tree[at] != null && seen.add(at);
        at = tree[at]!.parent
      ) {
        if (tree[at]!.name.isNotEmpty) names.insert(0, tree[at]!.name);
      }
      return names;
    }

    List<Map<String, Object?>> rows(String table) => !tables.contains(table)
        ? []
        : [
            // RowTyp 1 to wiersz z pomiarem, pozostałe to opisy i nagłówki
            for (final r in db!.select(
              'SELECT * FROM $table WHERE TAB_RowTyp=1 '
              'ORDER BY TAB_TreID, TAB_Index',
            ))
              {...r},
          ];

    final circuits = <Circuit>[];

    Circuit create(String table, Map<String, Object?> r) {
      final names = place(r['TAB_TreID'] as int? ?? 0);
      String level(int fromEnd) =>
          names.length > fromEnd ? names[names.length - 1 - fromEnd] : '';
      final type = _text(r, 'FuseType');
      // ten sam wiersz ma ten sam znak, więc drugi import go nie powtórzy
      final id = sha256
          .convert(
            utf8.encode(
              jsonEncode([table, names, r], toEncodable: (v) => '$v'),
            ),
          )
          .toString()
          .substring(0, 32);
      final c = Circuit(
        id: 'pe6-$id',
        name: _text(r, 'Name'),
        symbol: _isLabel(_text(r, 'FuseName')) ? _text(r, 'FuseName') : '',
        breaker: _isLabel(_text(r, 'FuseName')) ? '' : _text(r, 'FuseName'),
        room: level(0),
        floor: level(1),
        building: level(2),
        type: type.isEmpty ? 'B' : type,
        amps: _number(r, 'FuseIn'),
        rcdType: '',
      );
      circuits.add(c);
      return c;
    }

    /// Punkt o tym samym miejscu i nazwie, jeżeli jest dokładnie jeden.
    Circuit? samePoint(Map<String, Object?> r, bool Function(Circuit) free) {
      final names = place(r['TAB_TreID'] as int? ?? 0);
      final found = [
        for (final c in circuits)
          if (c.name == _text(r, 'Name') &&
              (_isLabel(_text(r, 'FuseName')) ? c.symbol : c.breaker) ==
                  _text(r, 'FuseName') &&
              c.room == (names.lastOrNull ?? '') &&
              free(c))
            c,
      ];
      return found.length == 1 ? found.single : null;
    }

    for (final r in rows(_loop)) {
      final network = _text(r, 'TypSieci');
      final c = create(_loop, r)
        ..zs = _number(r, 'Zs')
        ..ia = _number(r, 'FuseIa')
        ..isoShared = true;
      if (networks.contains(network)) c.network = network;
      c.pen = network == 'TN-C';
    }

    for (final table in _insulation) {
      for (final r in rows(table)) {
        final iso = <String, String>{};
        final lines = <String>{
          for (final l in ['1', '2', '3'])
            for (final other in ['PEN', 'PE', 'N'])
              if (_text(r, 'RL$l$other').isNotEmpty) l,
        };
        final three =
            lines.length > 1 ||
            ['RL1L2', 'RL2L3', 'RL3L1'].any((k) => _text(r, k).isNotEmpty) ||
            _text(r, 'ObwodTyp').toLowerCase().startsWith('trój');
        void take(String column, String pair) {
          if (_megaohms(r, column) case final v?) iso[pair] = v;
        }

        take('RL1L2', 'L1-L2');
        take('RL2L3', 'L2-L3');
        take('RL3L1', 'L1-L3');
        for (final l in ['1', '2', '3']) {
          for (final other in ['PEN', 'PE', 'N']) {
            take('RL$l$other', '${three ? 'L$l' : 'L'}-$other');
          }
        }
        take('RNPE', 'N-PE');
        final volts = _number(r, 'Uiso') ?? 500;
        // jeden obwód na zabezpieczenie: dopisz do jego punktów
        final fuse = _text(r, 'FuseName');
        bool sameFuse(Map<String, Object?> o) =>
            o['TAB_TreID'] == r['TAB_TreID'] && _text(o, 'FuseName') == fuse;
        // po modelu zabezpieczenia nie da się poznać obwodu
        final only =
            _isLabel(fuse) &&
            _insulation.expand(rows).where(sameFuse).length == 1;
        final names = place(r['TAB_TreID'] as int? ?? 0);
        final point = only
            ? circuits
                  .where(
                    (c) =>
                        c.symbol == fuse && c.room == (names.lastOrNull ?? ''),
                  )
                  .firstOrNull
            : null;
        var c = point;
        if (c == null) {
          c = create(table, r)..noLoop = true;
          // trzy wiersze L1, L2, L3 nie mogą wyglądać jak jeden obwód
          final phases = {
            for (final o in rows(table).where(sameFuse))
              for (final l in ['1', '2', '3'])
                if ([
                  'PEN',
                  'PE',
                  'N',
                ].any((x) => _text(o, 'RL$l$x').isNotEmpty))
                  l,
          };
          if (fuse.isNotEmpty && lines.length == 1 && phases.length > 1) {
            c.name = '${c.name} (L${lines.single})';
          }
        }
        c
          ..isoShared = false
          ..phases = three ? 3 : 1
          ..testVoltage = volts > 750 ? 1000 : (volts > 375 ? 500 : 250)
          ..iso.addAll(iso);
        if (table == 'TableR07') c.pen = true;
        if (_megaohms(r, 'Riso') case final v?) {
          c.riso = parseInsulation(v);
        }
      }
    }

    for (final r in rows(_rcd)) {
      var ma = _number(r, 'FuseIdn');
      // prąd różnicowy bywa zapisany w amperach
      if (ma != null && ma < 1) ma *= 1000;
      // RCD ma własny punkt; ten z pętlą zostaje za tym wyłącznikiem
      final behind = samePoint(r, (c) => !c.hasRcd);
      final c = create(_rcd, r)
        ..isoShared = true
        ..noLoop = true;
      if (behind != null) {
        if (behind.name.isNotEmpty) c.name = '${behind.name} (RCD)';
        behind
          ..rcdMa = ma?.round() ?? 30
          ..rcdType = _text(r, 'FuseType')
          ..rcdShared = true;
      }
      c
        ..rcdMa = ma?.round() ?? 30
        ..rcdType = _text(r, 'FuseType')
        ..rcdTrip = _number(r, 'Ia')
        ..rcdTime = _number(r, 'trcd')
        ..touch = _number(r, 'Ud');
    }

    for (final r in rows(_continuity)) {
      final c =
          samePoint(r, (c) => c.pe == null) ??
          (create(_continuity, r)
            ..isoShared = true
            ..noLoop = true);
      c.pe = _number(r, 'Rs');
    }

    final other = <Pe6Row>[];
    void row(
      String table,
      Map<String, Object?> r,
      String survey,
      Map<String, String?> fields,
    ) {
      final names = place(r['TAB_TreID'] as int? ?? 0);
      final id = sha256
          .convert(
            utf8.encode(
              jsonEncode([table, names, r], toEncodable: (v) => '$v'),
            ),
          )
          .toString()
          .substring(0, 16);
      other.add((
        survey: survey,
        id: 'pe6$id',
        fields: {
          'name': [
            ...names,
            _text(r, 'Name'),
          ].where((s) => s.isNotEmpty).join(', '),
          for (final e in fields.entries)
            if (e.value case final v? when v.isNotEmpty) e.key: v,
        },
      ));
    }

    String? number(Map<String, Object?> r, String column) {
      final v = _number(r, column);
      return v == null ? null : formatNumber(v);
    }

    for (final table in _earth) {
      for (final r in rows(table)) {
        row(table, r, 'earth', {
          'r': number(r, 'Rs'),
          'kp': number(r, 'Kg'),
          'ra': number(r, 'Ra'),
        });
      }
    }
    // silnik zwarty z połączonymi uzwojeniami i z rozdzielonymi
    for (final r in rows('TableR13')) {
      row('TableR13', r, 'motors', {
        'rodzaj': 'zwarty',
        'UVW-PE': _megaohms(r, 'Rsuvw'),
        'ra': _megaohms(r, 'Rauvw'),
      });
    }
    for (final r in rows('TableR14')) {
      row('TableR14', r, 'motors', {
        'rodzaj': 'rozdzielony',
        'U-PE': _megaohms(r, 'Risou'),
        'V-PE': _megaohms(r, 'Risov'),
        'W-PE': _megaohms(r, 'Risow'),
        'ra': _megaohms(r, 'Rauvw'),
      });
    }

    final skipped = <String, int>{};
    for (final t in data) {
      if (t == _loop || t == _rcd || t == _continuity) continue;
      if (_insulation.contains(t) || _earth.contains(t)) continue;
      if (t == 'TableR13' || t == 'TableR14') continue;
      final columns = db.select('PRAGMA table_info($t)');
      if (!columns.any((c) => c['name'] == 'TAB_RowTyp')) continue;
      final found = rows(t);
      if (found.isEmpty) continue;
      final labels = _labels(db, tables, t);
      for (final r in found) {
        final values = [
          for (final column in r.keys)
            if (column.startsWith('TAB_') &&
                !_service.contains(column) &&
                _text(r, column.substring(4)).isNotEmpty)
              '${labels[column] ?? column.substring(4)}: ${_text(r, column.substring(4))}',
        ];
        // wiersz bez żadnej wartości to nie pomiar
        if (values.isEmpty) {
          skipped[t] = (skipped[t] ?? 0) + 1;
          continue;
        }
        row(t, r, 'other', {
          'rodzaj': pe6TableNames[t] ?? t,
          'wartosci': values.join('; '),
        });
      }
    }
    final (forms, unrated) = _inspection(db, tables);
    return Pe6Import(
      circuits,
      skipped,
      forms: forms,
      unrated: unrated,
      rows: other,
      header: readPe6Header(db, tables),
    );
  } on SqliteException {
    throw const FormatException('Nie da się odczytać pliku PE6.');
  } on TypeError {
    throw const FormatException('Ten plik ma inny układ danych niż znany.');
  } finally {
    db?.close();
  }
}

/// „F1”, „Q12”: oznaczenie obwodu. Inne nazwy („G61”, „S301”) to model
/// zabezpieczenia.
bool _isLabel(String name) => RegExp(r'^[FQ] ?\d{1,3}$').hasMatch(name);
