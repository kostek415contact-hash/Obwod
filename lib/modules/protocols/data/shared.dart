import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/circuit.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';

/// Pomiary wspólne dla kilku punktów: izolacja obwodu i wyłącznik RCD.
/// Oznaczenie obwodu (F1, F2…), a gdy go brak, samo zabezpieczenie.
String _circuit(Circuit c) => c.symbol.isNotEmpty
    ? c.symbol
    : '${protectionLabel(c.type, formatNumber(c.amps ?? c.ia))}'
          '${c.phases == 3 ? ' 3-fazowy' : ''}';

String _rcd(Circuit c) =>
    '${c.rcdMa} mA typ ${c.rcdType}${c.selective ? ' S' : ''}';

/// Punkty odsyłają do pomiaru, którego nigdzie nie ma.
List<String> missingShared(List<Circuit> all) {
  final iso = {
    for (final c in all)
      if (!c.isoShared) _circuit(c),
  };
  final rcd = {
    for (final c in all)
      if (c.testsRcd) _rcd(c),
  };
  return [
    for (final name in {
      for (final c in all)
        // punkt z samym RCD nie należy do żadnego obwodu
        if (c.isoShared &&
            !(c.noLoop && c.testsRcd && c.symbol.isEmpty && c.amps == null) &&
            !iso.contains(_circuit(c)))
          _circuit(c),
    })
      'Brak pomiaru izolacji obwodu $name',
    for (final name in {
      for (final c in all)
        if (c.hasRcd && c.rcdShared && !rcd.contains(_rcd(c))) _rcd(c),
    })
      'Brak badania RCD $name',
  ];
}

/// Przed usunięciem punktu jego badania przejmuje następny z tej grupy.
void handOver(List<Circuit> all, Circuit removed) {
  final others = all.where((c) => c.id != removed.id);
  final same = [
    for (final c in others)
      if (removed.symbol.isNotEmpty &&
          !rcdOnly(c) &&
          c.board == removed.board &&
          c.symbol == removed.symbol)
        c,
  ];
  if (same.isNotEmpty && moveInsulation(removed, same)) {
    // izolacja należy do bezpiecznika, więc zostaje w obwodzie
  } else if (!removed.isoShared) {
    others
            .where(
              (c) =>
                  c.isoShared &&
                  !rcdOnly(c) &&
                  c.board == removed.board &&
                  _circuit(c) == _circuit(removed),
            )
            .firstOrNull
            ?.isoShared =
        false;
  }
  if (removed.testsRcd) {
    for (final c in others) {
      if (c.rcdShared && rcdSource(all, c)?.id == removed.id) {
        // bez różnicówki nie ma czego przenosić: obwód czeka na przypisanie
        unlinkRcd(c);
      } else if (c.testsRcd && c.rcdFrom == removed.id) {
        c.rcdFrom = removed.rcdFrom;
      }
    }
  }
}

/// Gdy z obwodu odchodzi punkt z jedynym odczytem izolacji, odczyt przejmuje
/// pierwszy z [rest].
bool moveInsulation(Circuit from, List<Circuit> rest) {
  bool read(Circuit c) => c.iso.isNotEmpty || c.riso != null;
  if (!read(from) || rest.any(read)) return false;
  rest.first
    ..iso.addAll(from.iso)
    ..riso = from.riso
    ..testVoltage = from.testVoltage
    ..isoShared = false;
  from
    ..iso.clear()
    ..riso = null;
  return true;
}

/// Sam pomiar izolacji obwodu, bez punktu: w drzewie to nagłówek obwodu.
bool isoOnly(Circuit c) =>
    c.noLoop &&
    c.zs == null &&
    c.zn == null &&
    !c.testsRcd &&
    (c.iso.isNotEmpty || c.riso != null);

final _meterName = RegExp(r'^Pomiar (\d+/\d+)');

/// Miernik zapisuje w jednej komórce Zs z gniazdka i izolację z bezpiecznika,
/// więc po imporcie są sklejone. Izolacja dostaje własną pozycję. Dotyczy
/// tylko punktów nazwanych przez miernik i bez oznaczenia obwodu. Zwraca,
/// czy coś się zmieniło.
bool splitInsulation(List<Circuit> all) {
  var changed = false;
  for (final c in all.toList()) {
    final cell = _meterName.firstMatch(c.name)?[1];
    if (cell == null || c.symbol.isNotEmpty) continue;
    if (c.zs == null && c.zn == null) continue;
    if (c.iso.isEmpty && c.riso == null) continue;
    final id = '${c.id}-iso';
    final own = Circuit.fromJson({
      ...c.toJson(),
      'id': all.any((o) => o.id == id) ? newId() : id,
      'name': 'Izolacja $cell',
      'zs': null,
      'zn': null,
      'pe': null,
      'rcdTime': null,
      'rcdTrip': null,
      'touch': null,
      'note': '',
      'noLoop': true,
      'isoShared': false,
    });
    // badanie różnicówki zostaje przy punkcie, obwód tylko za nią stoi
    if (own.testsRcd) {
      own
        ..rcbo = false
        ..rcdShared = true
        ..rcdFrom = c.id;
    }
    c
      ..iso.clear()
      ..riso = null
      ..isoShared = true;
    all.insert(all.indexOf(c), own);
    changed = true;
  }
  return changed;
}

/// Badanie różnicówki, za którą stoi [c]: wskazane ręcznie albo z importu, a
/// bez wskazania najbliższe wyżej o tych samych danych.
Circuit? rcdSource(List<Circuit> all, Circuit c) {
  if (!c.hasRcd) return null;
  // różnicówka nadrzędna tylko wskazana wprost
  if (c.testsRcd) {
    return all
        .where((o) => o.id == c.rcdFrom && o.id != c.id && o.testsRcd)
        .firstOrNull;
  }
  for (final id in [c.rcdFrom, '${c.id}-rcd']) {
    final linked = all.where((o) => o.id == id && o.testsRcd).firstOrNull;
    if (linked != null && linked.id != c.id) return linked;
  }
  bool same(Circuit o) => o.id != c.id && o.testsRcd && _rcd(o) == _rcd(c);
  return all.takeWhile((o) => o.id != c.id).where(same).lastOrNull ??
      all.where(same).firstOrNull;
}

/// Badania RCD po kolei: RCD1, RCD2…
Map<String, int> rcdNumbers(List<Circuit> all) {
  var n = 0;
  return {
    for (final c in all)
      if (c.testsRcd) c.id: ++n,
  };
}

/// Czy punkt ma własne wyniki RCD; wtedy nie można go podpiąć pod inne.
bool hasRcdReading(Circuit c) =>
    c.rcdTime != null ||
    c.rcdTrip != null ||
    c.touch != null ||
    c.rcdTime5 != null;

/// Wyłącznik [c] stoi za różnicówką badaną w [source].
void linkRcd(Circuit c, Circuit source) {
  c
    ..rcdMa = source.rcdMa
    ..rcdType = source.rcdType
    ..selective = source.selective
    ..rcdMaker = source.rcdMaker
    ..rcdModel = source.rcdModel
    ..rcdShared = true
    ..rcdFrom = source.id;
}

/// Po zmianie badania [before] na [after] obwody za nim dostają te same dane.
void followRcd(List<Circuit> all, Circuit before, Circuit after) {
  if (!before.testsRcd) return;
  if (before.rcdMa == after.rcdMa &&
      before.rcdType == after.rcdType &&
      before.selective == after.selective) {
    return;
  }
  final behind = [
    for (final o in all)
      if (o.rcdShared && rcdSource(all, o)?.id == before.id) o,
  ];
  for (final o in behind) {
    after.testsRcd ? linkRcd(o, after) : unlinkRcd(o);
  }
}

/// Wyłącznik bez różnicówki.
void unlinkRcd(Circuit c) {
  c
    ..rcdMa = null
    ..rcdShared = false
    ..rcdFrom = '';
}

/// Jeden pomiar izolacji na każdy bezpiecznik (oznaczenie F1, F2…). Punkt z
/// wpisanym odczytem nigdy go nie traci.
void balanceInsulation(List<Circuit> all) {
  final breakers = <String, List<Circuit>>{};
  for (final c in all) {
    if (c.symbol.isNotEmpty)
      breakers.putIfAbsent('${c.board}|${c.symbol}', () => []).add(c);
  }
  for (final points in breakers.values) {
    final read = [
      for (final c in points)
        if (c.iso.isNotEmpty || c.riso != null) c,
    ];
    final measured = read.isNotEmpty
        ? read
        : [points.where((c) => !c.isoShared).firstOrNull ?? points.first];
    for (final c in points) {
      c.isoShared = !measured.contains(c);
    }
  }
}

/// Ręczne przełączenie „Mierzyć”: pomiar przechodzi na ten punkt, a w tym
/// samym obwodzie zostają tylko te, które mają już odczyt.
void measureInsulation(List<Circuit> all, Circuit point, bool measure) {
  point.isoShared = !measure;
  if (!measure || point.symbol.isEmpty) return;
  for (final c in all) {
    if (c.id != point.id &&
        c.symbol == point.symbol &&
        c.board == point.board &&
        c.iso.isEmpty &&
        c.riso == null) {
      c.isoShared = true;
    }
  }
}

/// Pierwsze wolne oznaczenie po F1, F2…
String nextSymbol(List<Circuit> all) {
  var last = 0;
  for (final c in all) {
    final n = c.symbol.startsWith('F')
        ? int.tryParse(c.symbol.substring(1))
        : null;
    if (n != null && n > last) last = n;
  }
  return 'F${last + 1}';
}

/// Inne zabezpieczenie w punkcie, który korzystał z cudzego pomiaru, to inny
/// obwód. Zmiana w punkcie z pomiarem to poprawka całego obwodu.
void protectionChanged(List<Circuit> all, Circuit c) {
  if (!c.isoShared) return;
  c
    ..isoShared = false
    ..symbol = nextSymbol(all);
}

/// Własne zabezpieczenia (nazwa i Ia) użyte już w którymś punkcie. Nie mają
/// osobnej listy, więc synchronizują się razem z protokołami.
Map<String, double> ownProtections(Iterable<Protocol> all) => {
  for (final p in all)
    for (final c in p.circuits)
      if (!protectionTypes.containsKey(c.type) && c.ia != null) c.type: c.ia!,
};
