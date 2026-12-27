import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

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
