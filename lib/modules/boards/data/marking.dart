import 'package:obwod/modules/boards/data/device.dart';

/// To, co da się odczytać z napisów na czole aparatu. Czego nie widać,
/// zostaje puste: niczego nie zgadujemy.
class Marking {
  const Marking({
    this.kind,
    this.curve,
    this.amps,
    this.poles,
    this.rcdMa,
    this.rcdType,
    this.maker,
    this.model,
    this.spdClass,
  });

  final String? kind, curve, rcdType, maker, model, spdClass;
  final int? amps, poles, rcdMa;

  bool get isEmpty =>
      amps == null && rcdMa == null && spdClass == null && maker == null;
}

const _ratings = [2, 3, 4, 6, 10, 13, 16, 20, 25, 32, 40, 50, 63, 80, 100, 125];
const _residual = [10, 30, 100, 300, 500];

/// Napisy, po których poznajemy producenta (także dawne nazwy).
const _brands = {
  'EATON': 'Eaton',
  'MOELLER': 'Eaton',
  'HAGER': 'Hager',
  'LEGRAND': 'Legrand',
  'SCHNEIDER': 'Schneider',
  'MERLIN': 'Schneider',
  'ETIMAT': 'ETI',
  'NOARK': 'Noark',
  'ABB': 'ABB',
  'FAEL': 'Fael',
};

/// Serie aparatów: wzór i producent.
final _series = [
  (RegExp(r'\b(CLS\s?6|PL[67]|CFI\s?6|PF[67]|CKN\s?6|PFL\s?[67])\b'), 'Eaton'),
  (RegExp(r'\b(MBN|MCN|MBS|CDA|CDC|ADA|ADC)\s?\d{3}[A-Z]?\b'), 'Hager'),
  (RegExp(r'\b([TDR]X\s?3)\b'), 'Legrand'),
  (
    RegExp(r'\b(IC60[NHL]?|IK60N?|ACTI\s?9|EASY\s?9|RESI\s?9|IID)\b'),
    'Schneider',
  ),
  (RegExp(r'\b(ETIMAT\s?(6|10|T)|EFI-?[24]|KZS-?\d?M?)\b'), 'ETI'),
  (RegExp(r'\b(EX9[A-Z]{1,3}(-[A-Z0-9]+)?)\b'), 'Noark'),
  (
    RegExp(r'\b(SH?\s?20[1-4]|S\s?30[1-4]|F\s?20[24]|DS\s?20[1-4])[A-Z]?\b'),
    'ABB',
  ),
];

int? _number(String s) =>
    int.tryParse(s.replaceAll(RegExp('[Il|]'), '1').replaceAll('O', '0'));

Marking readMarking(List<String> rows) {
  final raw = rows.join('  ');
  final text = raw.toUpperCase();

  String? maker, model;
  for (final (pattern, brand) in _series) {
    final m = pattern.firstMatch(text);
    if (m != null) {
      model = m[0]!.replaceAll(RegExp(r'\s+'), '');
      maker = brand;
      break;
    }
  }
  for (final e in _brands.entries) {
    if (RegExp('\\b${e.key}').hasMatch(text)) maker = e.value;
  }

  // charakterystyka i prąd: B16, C 20
  String? curve;
  int? amps;
  for (final m in RegExp(
    r'(?<![A-Z0-9])([BCD])\s?([0-9IlO|]{1,3})(?![0-9A-Za-z])',
  ).allMatches(raw)) {
    final value = _number(m[2]!);
    if (value != null && _ratings.contains(value)) {
      curve = m[1];
      amps = value;
      break;
    }
  }

  // czułość: 30 mA albo IΔn 0,03 A
  int? rcdMa;
  final milli = RegExp(r'(?<![\d,.])(\d{2,3})\s?M\s?A\b').firstMatch(text);
  if (milli != null) rcdMa = int.parse(milli[1]!);
  final fraction = RegExp(r'0[.,](\d{1,3})\s?A\b').firstMatch(text);
  if (rcdMa == null && fraction != null) {
    rcdMa = int.parse(fraction[1]!.padRight(3, '0'));
  }
  if (!_residual.contains(rcdMa)) rcdMa = null;

  // prąd bez charakterystyki: rozłącznik albo różnicówka
  if (amps == null) {
    for (final m in RegExp(
      r'(?<![\d,./])(\d{1,3})\s?A(?![A-Z0-9])',
    ).allMatches(text)) {
      final value = int.parse(m[1]!);
      if (_ratings.contains(value) && value >= 16) {
        amps = value;
        break;
      }
    }
  }

  String? spdClass;
  if (RegExp(r'\b(UC|IMAX|IIMP)\b').hasMatch(text)) {
    final types = {
      for (final m in RegExp(
        r'\b(?:T|TYPE|TYP|KLASA)\s?([123])\b',
      ).allMatches(text))
        'T${m[1]}',
    }.toList()..sort();
    final joined = types.join('+');
    if (spdClasses.containsKey(joined)) spdClass = joined;
  }

  // typ różnicówki tylko wtedy, gdy jest napisany słowem; sam symbol fali
  // nie jest czytelny dla rozpoznawania tekstu
  final written = RegExp(r'\bTYPE?\s?(AC|A|F|B\+|B)(?![A-Z0-9])')
      .firstMatch(text);
  final poles = RegExp(r'(?<![A-Z0-9])([1-4])\s?P(?![A-Z])').firstMatch(text);

  final kind = spdClass != null
      ? 'spd'
      : rcdMa != null
      ? (curve == null ? 'rcd' : 'rcbo')
      : curve != null
      ? 'mcb'
      : amps != null
      ? 'switch'
      : null;

  return Marking(
    kind: kind,
    curve: curve,
    amps: spdClass != null ? null : amps,
    poles: poles == null ? null : int.parse(poles[1]!),
    rcdMa: rcdMa,
    rcdType: rcdMa == null ? null : written?[1],
    maker: maker,
    model: model,
    spdClass: spdClass,
  );
}

/// Zbiera odczyty z kolejnych klatek: wartość liczy się dopiero, gdy
/// pojawiła się co najmniej dwa razy, a wygrywa najczęstsza.
class MarkingVotes {
  final _votes = <String, Map<Object, int>>{};

  void add(Marking m) {
    void vote(String key, Object? value) {
      if (value == null) return;
      final of = _votes.putIfAbsent(key, () => {});
      of[value] = (of[value] ?? 0) + 1;
    }

    vote('kind', m.kind);
    vote('curve', m.curve);
    vote('amps', m.amps);
    vote('poles', m.poles);
    vote('rcdMa', m.rcdMa);
    vote('rcdType', m.rcdType);
    vote('maker', m.maker);
    vote('model', m.model);
    vote('spdClass', m.spdClass);
  }

  T? _best<T>(String key) {
    final of = _votes[key]?.entries.where((e) => e.value >= 2).toList();
    if (of == null || of.isEmpty) return null;
    of.sort((a, b) => b.value - a.value);
    return of.first.key as T;
  }

  Marking get result => Marking(
    // różnicówka z charakterystyką to RCBO, nawet gdy zwykle czytamy część
    kind: _best<int>('rcdMa') != null
        ? (_best<String>('curve') == null ? 'rcd' : 'rcbo')
        : _best('kind'),
    curve: _best('curve'),
    amps: _best('amps'),
    poles: _best('poles'),
    rcdMa: _best('rcdMa'),
    rcdType: _best('rcdType'),
    maker: _best('maker'),
    model: _best('model'),
    spdClass: _best('spdClass'),
  );

  void clear() => _votes.clear();
}
