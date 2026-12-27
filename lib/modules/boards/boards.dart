import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../../core/database.dart';
import '../protocols/protocols.dart';

/// Rodzaje aparatów na szynie.
const deviceKinds = {
  'mcb': 'Wyłącznik',
  'rcd': 'RCD',
  'rcbo': 'RCBO',
  'switch': 'Rozłącznik',
  'spd': 'Ogranicznik przepięć',
  'other': 'Inne',
};

const rcdTypes = ['AC', 'A', 'F', 'B', 'B+'];

const makers = [
  'Eaton',
  'Hager',
  'Legrand',
  'Schneider',
  'ETI',
  'Noark',
  'ABB',
  'Fael',
];

/// Klasy ograniczników: typ i dawne oznaczenie literowe.
const spdClasses = {
  'T1': 'T1 (B)',
  'T1+T2': 'T1+T2 (B+C)',
  'T2': 'T2 (C)',
  'T2+T3': 'T2+T3 (C+D)',
  'T3': 'T3 (D)',
};

const sections = ['1,5', '2,5', '4', '6', '10', '16'];

/// Liczba żył: faza lub trzy fazy, plus N i PE albo jeden wspólny PEN.
int cores(int poles, bool pen) => (poles >= 3 ? 3 : 1) + (pen ? 1 : 2);

/// Zmienia liczbę żył w przewodzie wybranym z listy; wpisany ręcznie zostaje.
String fitCable(String cable, int poles, bool pen) {
  final m = RegExp(r'^\d×([\d,]+( Al)?)$').firstMatch(cable);
  return m == null ? cable : '${cores(poles, pen)}×${m[1]}';
}

const _prefixes = {
  'mcb': 'F',
  'rcbo': 'F',
  'rcd': 'RCD',
  'switch': 'Q',
  'spd': 'SPD',
  'other': 'X',
};

class Device {
  Device({
    String? id,
    this.row = 0,
    this.kind = 'mcb',
    this.name = '',
    this.type = 'B',
    this.amps,
    this.poles = 1,
    this.cable = '',
    this.rcdMa,
    this.rcdType = '',
    this.selective = false,
    this.rcdId,
    this.note = '',
    this.maker = '',
    this.model = '',
    this.pen = false,
    this.spdClass = '',
  }) : id = id ?? newId();

  final String id;
  int row, poles;
  String kind, name, type, cable, rcdType, note, maker, model, spdClass;

  /// Stara instalacja bez osobnego PE.
  bool pen;
  double? amps;
  int? rcdMa;
  bool selective;

  /// Wyłącznik różnicowy, za którym jest obwód.
  String? rcdId;

  bool get isCircuit => kind == 'mcb' || kind == 'rcbo';
  bool get hasRcd => kind == 'rcd' || kind == 'rcbo';

  String get product => [maker, model].where((s) => s.isNotEmpty).join(' ');

  /// Różnicówka przed przewodem PEN nie działa jak powinna.
  bool get rcdOnPen => pen && isCircuit && (kind == 'rcbo' || rcdId != null);

  /// Krótki opis, np. „B16 · 3×2,5”.
  String get spec {
    // ogranicznik przepięć nie ma prądu znamionowego, tylko klasę
    final a = amps == null || kind == 'spd' ? '' : formatNumber(amps);
    return [
      if (isCircuit) '$type$a' else if (a.isNotEmpty) '$a A',
      if (poles > 1) '${poles}P',
      if (kind == 'spd' && spdClass.isNotEmpty)
        'klasa ${spdClasses[spdClass] ?? spdClass}',
      if (hasRcd && rcdMa != null) '$rcdMa mA',
      if (hasRcd && rcdType.isNotEmpty) 'typ $rcdType${selective ? ' S' : ''}',
      if (isCircuit && cable.isNotEmpty) cable,
    ].join(' · ');
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'row': row,
    'kind': kind,
    'name': name,
    'type': type,
    'amps': amps,
    'poles': poles,
    'cable': cable,
    'rcdMa': rcdMa,
    'rcdType': rcdType,
    'selective': selective,
    'rcdId': rcdId,
    'note': note,
    'maker': maker,
    'model': model,
    'pen': pen,
    'spdClass': spdClass,
  };

  static Device fromJson(Map<String, dynamic> j) {
    String s(String k, [String or = '']) => j[k] as String? ?? or;
    return Device(
      id: j['id'] as String,
      row: (j['row'] as num).toInt(),
      kind: s('kind', 'other'),
      name: s('name'),
      type: s('type', 'B'),
      amps: (j['amps'] as num?)?.toDouble(),
      poles: (j['poles'] as num?)?.toInt() ?? 1,
      cable: s('cable'),
      rcdMa: (j['rcdMa'] as num?)?.toInt(),
      rcdType: s('rcdType'),
      selective: j['selective'] as bool? ?? false,
      rcdId: j['rcdId'] as String?,
      note: s('note'),
      maker: s('maker'),
      model: s('model'),
      pen: j['pen'] as bool? ?? false,
      spdClass: s('spdClass'),
    );
  }
}

class Board {
  Board({
    String? id,
    required this.clientId,
    required this.name,
    int? createdAt,
    this.rows = 1,
    List<Device>? devices,
  }) : id = id ?? newId(),
       createdAt = createdAt ?? now(),
       devices = devices ?? [];

  final String id, clientId;
  String name;
  final int createdAt;
  int rows;

  /// Kolejność na szynie to kolejność na liście w obrębie rzędu.
  final List<Device> devices;

  List<Device> row(int r) => devices.where((d) => d.row == r).toList();

  /// Od lewego górnego rogu.
  List<Device> get ordered => [for (var r = 0; r < rows; r++) ...row(r)];

  Device? byId(String? id) => devices.where((d) => d.id == id).firstOrNull;

  /// Oznaczenia F1, F2…, RCD1… nadawane według kolejności.
  Map<String, String> get labels {
    final count = <String, int>{};
    return {
      for (final d in ordered)
        d.id: () {
          final p = _prefixes[d.kind] ?? 'X';
          return '$p${count[p] = (count[p] ?? 0) + 1}';
        }(),
    };
  }

  /// Nowy aparat w rzędzie: podobny do poprzedniego, za ostatnim RCD.
  Device next(int r) {
    final before = [for (var i = 0; i <= r; i++) ...row(i)];
    final last = before.where((d) => d.kind == 'mcb').lastOrNull;
    return Device(
      row: r,
      type: last?.type ?? 'B',
      amps: last == null ? 16 : last.amps,
      // nowy aparat ma jeden biegun, więc żyły liczymy od nowa
      cable: fitCable(last?.cable ?? '', 1, last?.pen ?? false),
      maker: last?.maker ?? '',
      model: last?.model ?? '',
      pen: last?.pen ?? false,
      // za różnicówką nie może być starego obwodu z PEN
      rcdId: (last?.pen ?? false)
          ? null
          : before.where((d) => d.kind == 'rcd').lastOrNull?.id,
    );
  }

  void put(Device d) {
    final i = devices.indexWhere((x) => x.id == d.id);
    if (i < 0) {
      devices.add(d);
    } else {
      devices[i] = d;
    }
  }

  void remove(Device d) {
    devices.removeWhere((x) => x.id == d.id);
    for (final x in devices) {
      if (x.rcdId == d.id) x.rcdId = null;
    }
  }

  /// Przesuwa aparat o jedno miejsce w swoim rzędzie.
  void move(Device d, int by) {
    final line = row(d.row);
    final to = line.indexWhere((x) => x.id == d.id) + by;
    if (to < 0 || to >= line.length) return;
    final a = devices.indexWhere((x) => x.id == d.id);
    final b = devices.indexWhere((x) => x.id == line[to].id);
    final other = devices[b];
    devices[b] = devices[a];
    devices[a] = other;
  }

  /// Obwody do protokołu, bez tych, które już w nim są.
  List<Circuit> circuits(Set<String> present) {
    final marks = labels;
    return [
      for (final d in ordered)
        if (d.isCircuit && !present.contains(d.id))
          () {
            final rcd = d.kind == 'rcbo' ? d : byId(d.rcdId);
            return Circuit(
              id: d.id,
              name: d.name,
              symbol: marks[d.id]!,
              breaker: d.product,
              pen: d.pen,
              room: name,
              type: d.type,
              amps: d.amps,
              phases: d.poles >= 3 ? 3 : 1,
              rcdMa: rcd?.rcdMa,
              rcdType: rcd == null ? 'AC' : rcd.rcdType,
              selective: rcd?.selective ?? false,
            );
          }(),
    ];
  }
}

class BoardRepo {
  BoardRepo(this.db);
  final Database db;

  Board _from(Row r) {
    final d = jsonDecode(r['data'] as String) as Map<String, dynamic>;
    return Board(
      id: r['id'] as String,
      clientId: r['client_id'] as String,
      name: r['name'] as String,
      createdAt: r['created_at'] as int,
      rows: (d['rows'] as num).toInt(),
      devices: [
        for (final x in d['devices'] as List)
          Device.fromJson(x as Map<String, dynamic>),
      ],
    );
  }

  List<Board> ofClient(String clientId) => db
      .select(
        'SELECT * FROM boards WHERE deleted=0 AND client_id=? ORDER BY created_at',
        [clientId],
      )
      .map(_from)
      .toList();

  void save(Board b) => db.execute(
    'INSERT OR REPLACE INTO boards(id,client_id,name,created_at,data,updated_at,deleted) VALUES(?,?,?,?,?,?,0)',
    [
      b.id,
      b.clientId,
      b.name,
      b.createdAt,
      jsonEncode({
        'rows': b.rows,
        'devices': [for (final d in b.devices) d.toJson()],
      }),
      now(),
    ],
  );

  void delete(String id) => db.execute(
    'UPDATE boards SET deleted=1, updated_at=? WHERE id=?',
    [now(), id],
  );
}
