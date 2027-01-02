import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protections.dart';

export 'package:obwod/modules/protocols/data/protections.dart';

/// Wartość wpisana z klawiatury: przecinek lub kropka, puste = brak.
double? parseNumber(String text) {
  final v = double.tryParse(text.trim().replaceAll(',', '.'));
  return v == null || !v.isFinite || v < 0 ? null : v;
}

String formatNumber(double? v, [int digits = 2]) {
  if (v == null) return '';
  var s = v.toStringAsFixed(digits);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s.replaceAll('.', ',');
}

const networks = ['TN-S', 'TN-C-S', 'TN-C', 'TT'];

enum Verdict {
  ok('pozytywna'),
  fail('negatywna'),
  incomplete('niepełne dane');

  const Verdict(this.label);
  final String label;
}

/// Pary żył do pomiaru izolacji. W TN-C przewód N i PE to jeden PEN.
List<String> isolationPairs(int phases, String network, {bool pen = false}) {
  final lines = phases == 3 ? ['L1', 'L2', 'L3'] : ['L'];
  if (network == 'TN-C') pen = true;
  return [
    if (phases == 3) ...['L1-L2', 'L1-L3', 'L2-L3'],
    for (final l in lines) '$l-${pen ? 'PEN' : 'N'}',
    if (!pen) ...[for (final l in lines) '$l-PE', 'N-PE'],
  ];
}

/// Wynik izolacji bywa wpisany jako „>999”.
double? parseInsulation(String text) =>
    parseNumber(text.trim().replaceFirst(RegExp(r'^>\s*'), ''));

/// Znak, którego nie da się wpisać z klawiatury.
const levelSeparator = '\u001f';

class Circuit {
  Circuit({
    String? id,
    this.name = '',
    this.breaker = '',
    this.maker = '',
    this.rcdMaker = '',
    this.rcdModel = '',
    this.symbol = '',
    this.room = '',
    this.floor = '',
    this.building = '',
    this.selv = false,
    this.rcdShared = false,
    this.rcdFrom = '',
    this.rcbo = false,
    this.board = '',
    this.isoShared = false,
    this.type = 'B',
    this.amps,
    this.ia,
    this.zs,
    this.zn,
    this.noLoop = false,
    this.phases = 1,
    this.testVoltage = 500,
    this.riso,
    Map<String, String>? iso,
    this.rcdMa,
    this.rcdType = 'AC',
    this.rcdButton = true,
    this.selective = false,
    this.pen = false,
    this.network = '',
    this.rcdTime,
    this.rcdTrip,
    this.touch,
    this.pe,
    this.note = '',
  }) : id = id ?? newId(),
       iso = iso ?? {};

  /// Stały znak obwodu, potrzebny do łączenia zmian z dwóch urządzeń.
  final String id;

  String name, breaker, symbol, room, type, rcdType, note;

  /// Producent zabezpieczenia ([breaker] to jego model) oraz producent i model
  /// wyłącznika różnicowoprądowego.
  String maker, rcdMaker, rcdModel;

  String get breakerProduct => _product(maker, breaker);
  String get rcdProduct => _product(rcdMaker, rcdModel);
  static String _product(String maker, String model) =>
      [maker, model].where((s) => s.isNotEmpty).join(' ');

  /// Piętro albo część budynku: wyższy poziom drzewa niż [room].
  String floor;

  /// Budynek, gdy obiekt ma ich kilka: poziom drzewa nad [floor].
  String building;

  /// Budynek i piętro razem: po tym grupuje się i porównuje punkty.
  String get level =>
      building.isEmpty ? floor : '$building$levelSeparator$floor';
  set level(String v) {
    final at = v.indexOf(levelSeparator);
    building = at < 0 ? '' : v.substring(0, at);
    floor = v.substring(at + 1);
  }

  /// Obwód SELV lub PELV: inny próg rezystancji izolacji.
  bool selv;

  /// Prąd znamionowy zabezpieczenia i ręcznie podany prąd wyłączający (inne).
  /// [riso] to jedna wartość izolacji z protokołów sprzed wersji 0.6.
  double? zn;

  /// Wiersz z samą izolacją, RCD albo ciągłością: pętli tu się nie mierzy.
  bool noLoop;

  /// Prąd zwarciowy L-N, z pętli mierzonej pod kątem zabezpieczenia.
  double? shortCurrentN(double u0) => zn == null || zn == 0 ? null : u0 / zn!;

  double? amps, ia, zs, riso, rcdTime, rcdTrip, touch, pe;

  /// Czas zadziałania RCD przy 5×IΔn. Import z miernika zapisuje go w uwadze;
  /// bywa jedynym pomiarem czasu, więc pokazujemy go w miejscu t.
  double? get rcdTime5 {
    final m = RegExp(r'RCD przy 5×IΔn: (\d+) ms').firstMatch(note);
    return m == null ? null : double.parse(m[1]!);
  }

  set rcdTime5(double? v) {
    note = note
        .replaceAll(RegExp(r'(; )?RCD przy 5×IΔn: \d+ ms'), '')
        .replaceFirst(RegExp('^; '), '');
    if (v == null) return;
    final line = 'RCD przy 5×IΔn: ${formatNumber(v, 0)} ms';
    note = note.isEmpty ? line : '$note; $line';
  }

  /// Czas RCD do wydruku i list; sam pomiar przy 5×IΔn jest tak oznaczony.
  String get rcdTimeText => [
    if (rcdTime != null) formatNumber(rcdTime, 0),
    if (rcdTime5 != null) '${formatNumber(rcdTime5, 0)} (5×)',
  ].join(' / ');
  int phases, testVoltage;
  final Map<String, String> iso;
  int? rcdMa;
  bool selective, rcdButton;

  /// Stara instalacja: wspólny przewód PEN zamiast osobnych N i PE.
  bool pen;

  /// Układ sieci w tym punkcie; pusty: domyślny z protokołu. Jeden obiekt
  /// może mieć kilka układów.
  String network;

  bool get hasRcd => rcdMa != null;

  /// Za wyłącznikiem, który bada się w innym punkcie: jedno RCD chroni zwykle
  /// kilka punktów, a mierzy się je raz.
  bool rcdShared;

  /// Punkt z badaniem tej różnicówki; pusty: dobierany po jej danych.
  String rcdFrom;

  /// Wyłącznik i różnicówka w jednym aparacie (RCBO): jeden wiersz z wynikami
  /// obu. Bez tego znaku badanie RCD dostaje własną pozycję.
  bool rcbo;

  /// Rozdzielnica; pusta: główna (RG).
  String board;

  /// Izolację mierzy się raz na obwód, nie w każdym jego gnieździe.
  bool isoShared;

  /// Czy w tym punkcie wpisuje się badanie RCD.
  bool get testsRcd => hasRcd && !rcdShared;

  /// Spodziewany prąd zwarciowy z pomiaru pętli.
  double? shortCurrent(double u0) => zs == null || zs == 0 ? null : u0 / zs!;

  double? get tripCurrent {
    if (isFuse(type)) return fuseCurrent(type, amps);
    final factor = tripFactors[type];
    if (factor == null) return ia;
    return amps == null ? null : amps! * factor;
  }

  /// Ten sam obwód bez wyników pomiarów: do nowego punktu, powielania i serii.
  Circuit blankCopy({String name = '', String? symbol}) => Circuit(
    name: name,
    symbol: symbol ?? this.symbol,
    floor: floor,
    building: building,
    room: room,
    breaker: breaker,
    maker: maker,
    rcdMaker: rcdMaker,
    rcdModel: rcdModel,
    pen: pen,
    network: network,
    selv: selv,
    phases: phases,
    rcdType: rcdType,
    type: type,
    amps: amps,
    ia: ia,
    testVoltage: testVoltage,
    rcdMa: rcdMa,
    selective: selective,
    // nowy punkt za tym samym wyłącznikiem nie dostaje drugiego badania;
    // RCBO to osobny aparat, więc jego kopia ma własne
    rcdShared: hasRcd && !rcbo,
    rcdFrom: rcbo ? rcdFrom : (testsRcd ? id : rcdFrom),
    rcbo: rcbo,
    board: board,
    isoShared: true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'breaker': breaker,
    if (maker.isNotEmpty) 'maker': maker,
    if (rcdMaker.isNotEmpty) 'rcdMaker': rcdMaker,
    if (rcdModel.isNotEmpty) 'rcdModel': rcdModel,
    'symbol': symbol,
    'room': room,
    'type': type,
    'amps': amps,
    'ia': ia,
    'zs': zs,
    if (zn != null) 'zn': zn,
    if (noLoop) 'noLoop': true,
    'phases': phases,
    'testVoltage': testVoltage,
    'riso': riso,
    'iso': Map.of(iso),
    'rcdMa': rcdMa,
    'rcdType': rcdType,
    'rcdButton': rcdButton,
    'selective': selective,
    'pen': pen,
    'rcdTime': rcdTime,
    'rcdTrip': rcdTrip,
    'touch': touch,
    'pe': pe,
    'note': note,
    if (floor.isNotEmpty) 'floor': floor,
    if (building.isNotEmpty) 'building': building,
    if (network.isNotEmpty) 'network': network,
    if (selv) 'selv': true,
    if (rcdShared) 'rcdShared': true,
    if (rcdFrom.isNotEmpty) 'rcdFrom': rcdFrom,
    if (rcbo) 'rcbo': true,
    if (board.isNotEmpty) 'board': board,
    if (isoShared) 'isoShared': true,
  };

  static Circuit fromJson(Map<String, dynamic> j, [String? oldId]) {
    double? n(String k) => (j[k] as num?)?.toDouble();
    String s(String k, [String or = '']) => j[k] as String? ?? or;
    return Circuit(
      id: j['id'] as String? ?? oldId,
      name: s('name'),
      breaker: s('breaker'),
      maker: s('maker'),
      rcdMaker: s('rcdMaker'),
      rcdModel: s('rcdModel'),
      symbol: s('symbol'),
      room: s('room'),
      floor: s('floor'),
      building: s('building'),
      selv: j['selv'] as bool? ?? false,
      rcdShared: j['rcdShared'] as bool? ?? false,
      rcdFrom: s('rcdFrom'),
      rcbo: j['rcbo'] as bool? ?? false,
      board: s('board'),
      isoShared: j['isoShared'] as bool? ?? false,
      type: s('type', 'B'),
      amps: n('amps'),
      ia: n('ia'),
      zs: n('zs'),
      zn: n('zn'),
      noLoop: j['noLoop'] as bool? ?? false,
      phases: (j['phases'] as num?)?.toInt() ?? 1,
      testVoltage: (j['testVoltage'] as num?)?.toInt() ?? 500,
      riso: n('riso'),
      // kopia, bo mapa źródłowa bywa zapamiętana
      iso: switch (j['iso']) {
        final Map<String, dynamic> m => Map<String, String>.from(m),
        _ => null,
      },
      rcdMa: (j['rcdMa'] as num?)?.toInt(),
      rcdType: s('rcdType', 'AC'),
      rcdButton: j['rcdButton'] as bool? ?? true,
      selective: j['selective'] as bool? ?? false,
      pen: j['pen'] as bool? ?? false,
      network: s('network'),
      rcdTime: n('rcdTime'),
      rcdTrip: n('rcdTrip'),
      touch: n('touch'),
      pe: n('pe'),
      note: s('note'),
    );
  }
}
