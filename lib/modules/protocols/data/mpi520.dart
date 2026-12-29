/// Odczyt pamięci miernika Sonel MPI-520 po USB. Układ odtworzony z nagrania
/// transmisji i porównany z plikiem `.val6` z tego samego odczytu (firmware
/// 2.96): pętla L-PE za RCD, RCD prądem pulsującym i izolacja przez UNI-Schuko
/// z banku 1. Program tylko czyta; nic w mierniku nie zmienia.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sonel.dart';

/// Połączenie z miernikiem. [read] oddaje to, co przyszło (najwyżej [max]
/// bajtów), albo nic po krótkim czekaniu.
abstract class MeterLink {
  Future<void> write(List<int> bytes);
  Future<List<int>> read(int max);
  Future<void> close();
}

const _file = 'A2:/Measures/';
const _header = 16, _record = 407, _dates = 28, _cells = 99, _banks = 10;
const _slots = 7, _block = 139;

/// Miejsca funkcji w komórce, które program umie czytać.
const _loop = 2, _rcd = 3, _iso = 5;

int crc16(List<int> bytes) {
  var c = 0;
  for (final b in bytes) {
    c ^= b << 8;
    for (var i = 0; i < 8; i++) {
      c = (c & 0x8000) != 0 ? ((c << 1) ^ 0x1021) & 0xFFFF : (c << 1) & 0xFFFF;
    }
  }
  return c;
}

/// Ramka do miernika: długość, treść i CRC.
Uint8List meterFrame(List<int> payload) {
  final body = [payload.length, ...payload];
  final crc = crc16(body);
  return Uint8List.fromList([...body, crc & 0xFF, crc >> 8]);
}

List<int> _u32(int v) => [for (var i = 0; i < 4; i++) (v >> (8 * i)) & 0xFF];

const _noAnswer = FormatException(
  'Miernik nie odpowiada. Sprawdź, czy przełącznik jest na MEM, i podłącz '
  'kabel jeszcze raz.',
);

class _Meter {
  _Meter(this.link, this.patience);
  final MeterLink link;

  /// Ile pustych odczytów z rzędu znaczy, że nic więcej nie przyjdzie.
  final int patience;

  /// Czeka na dokładnie [size] bajtów.
  Future<Uint8List> receive(int size) async {
    final out = <int>[];
    var quiet = 0;
    while (out.length < size) {
      final part = await link.read(size - out.length);
      if (part.isEmpty) {
        if (++quiet >= patience) throw _noAnswer;
        continue;
      }
      quiet = 0;
      out.addAll(part);
    }
    return Uint8List.fromList(out);
  }

  static Uint8List _checked(Uint8List b) {
    if (b.length < 3 ||
        crc16(b.sublist(0, b.length - 2)) !=
            (b[b.length - 2] | b[b.length - 1] << 8)) {
      throw const FormatException('Błąd transmisji. Spróbuj jeszcze raz.');
    }
    return b.sublist(0, b.length - 2);
  }

  Future<Uint8List> ask(List<int> payload, int size) async {
    await link.write(meterFrame(payload));
    return _checked(await receive(size));
  }

  /// Fragment pliku w pamięci miernika; bez [at] cały (mały) plik.
  Future<Uint8List> fetch(String name, [int? at, int? length]) async {
    final path = ascii.encode('$_file$name');
    final info = await ask([
      ...ascii.encode(at == null ? 'KHI' : 'KHs'),
      if (at != null) ...[..._u32(at), ..._u32(length!)],
      path.length,
      ...path,
    ], 10);
    if (info[0] != 0x53 || info[1] != 0) {
      throw const FormatException('Miernik odmówił odczytu pamięci.');
    }
    final d = ByteData.sublistView(info);
    final total = d.getUint32(2, Endian.little);
    final blocks = d.getUint16(6, Endian.little);
    if (total > 100000 || blocks > 1000) {
      throw const FormatException('Nieznany układ pamięci miernika.');
    }
    await link.write(meterFrame(ascii.encode('KHT')));
    final raw = await receive(blocks * _block + 3);
    final out = <int>[];
    for (var i = 0; i < blocks; i++) {
      final block = _checked(raw.sublist(i * _block, (i + 1) * _block));
      if (block[0] != 0x44 || block[4] > _block - 7) {
        throw const FormatException('Błąd transmisji. Spróbuj jeszcze raz.');
      }
      out.addAll(block.sublist(5, 5 + block[4]));
    }
    _checked(raw.sublist(blocks * _block));
    if (out.length != total) {
      throw const FormatException('Błąd transmisji. Spróbuj jeszcze raz.');
    }
    return Uint8List.fromList(out);
  }
}

/// Godzina zapisana w 32 bitach: rok, miesiąc, dzień, godzina i minuta.
DateTime? meterTime(int v) {
  final year = v & 0xFFF, month = (v >> 12) & 0xF, day = (v >> 16) & 0x1F;
  final hour = (v >> 21) & 0x1F, minute = v >>> 26;
  if (year < 2000 || month < 1 || month > 12 || day < 1 || hour > 23) {
    return null;
  }
  return DateTime(year, month, day, hour, minute);
}

/// Miernik pokazuje trzy cyfry znaczące; tyle samo trafia do protokołu.
double _shown(double v) => v == 0 ? 0 : double.parse(v.toStringAsPrecision(3));

/// Liczba z rekordu albo null, gdy miejsce jest puste.
double? _float(ByteData d, int at) {
  final v = d.getFloat32(at, Endian.little);
  return v.isFinite && v >= 0 && v < 1e12 ? v : null;
}

/// Powyżej 2 GΩ miernik pokazuje „>2,00 GΩ”, więc nie podajemy więcej.
String? _insulation(double? ohms) => ohms == null
    ? null
    : ohms > 2e9
    ? '>2000'
    : formatNumber(_shown(ohms) / 1e6);

String _hex(List<int> b) =>
    [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

/// Surowa zawartość pamięci pomiarów, do rozpoznania rodzajów, których
/// program jeszcze nie czyta. Bez numeru seryjnego miernika.
Future<String> dumpMpi520(
  MeterLink link, {
  void Function(double)? progress,
  int patience = 6,
}) async {
  final meter = _Meter(link, patience);
  while ((await link.read(4096)).isNotEmpty) {}
  final id = latin1.decode(await meter.ask(ascii.encode('V'), 18));
  if (!id.startsWith('MPI520')) {
    throw const FormatException('To nie jest miernik MPI-520.');
  }
  final counts = [
    for (var bank = 1; bank <= _banks; bank++)
      (await meter.ask([...ascii.encode('Kl'), bank], 3))[0],
  ];
  final map = await meter.fetch('.metadata');
  final used = [
    for (var c = 0; c < _banks * _cells; c++)
      if (List.generate(_slots, (s) => c * _slots + s).any(
        (bit) =>
            _header + bit ~/ 8 < map.length &&
            map[_header + bit ~/ 8] & (1 << (bit % 8)) != 0,
      ))
        c,
  ];
  final cells = <Map<String, Object>>[];
  for (final (n, c) in used.indexed) {
    progress?.call(n / used.length);
    cells.add({
      'bank': c ~/ _cells + 1,
      'cell': c % _cells + 1,
      'record': _hex(
        await meter.fetch('measures.arch', _header + c * _record, _record),
      ),
      'dates': _hex(
        await meter.fetch('measdate.arch', _header + c * _dates, _dates),
      ),
    });
  }
  return jsonEncode({
    'meter': id.trim(),
    'counts': counts,
    'metadata': _hex(map),
    'cells': cells,
  });
}

/// Czyta bank 1. Rzuca [FormatException] z komunikatem dla użytkownika.
Future<SonelImport> readMpi520(
  MeterLink link, {
  void Function(double)? progress,
  int patience = 6,
}) async {
  final meter = _Meter(link, patience);
  // resztki po przerwanym odczycie
  while ((await link.read(4096)).isNotEmpty) {}
  final id = latin1.decode(await meter.ask(ascii.encode('V'), 18));
  if (!id.startsWith('MPI520')) {
    throw const FormatException('To nie jest miernik MPI-520.');
  }
  final info = await meter.ask([
    ...ascii.encode('KG'),
    ...ascii.encode('A0:serial.arch'),
    0,
  ], 138);
  final serial = info.length > 4
      ? latin1.decode(info.sublist(4).takeWhile((b) => b != 0).toList())
      : '';
  final counts = [
    for (var bank = 1; bank <= _banks; bank++)
      (await meter.ask([...ascii.encode('Kl'), bank], 3))[0],
  ];
  final others = [
    for (var i = 1; i < _banks; i++)
      if (counts[i] > 0) i + 1,
  ];
  if (counts[0] == 0) {
    throw FormatException(
      others.isEmpty
          ? 'W pamięci miernika nie ma pomiarów.'
          : 'Na razie umiem czytać tylko bank 1, a pomiary są w bankach '
                '${others.join(', ')}.',
    );
  }
  final map = await meter.fetch('.metadata');
  if (map.length < _header + (_banks * _cells * _slots + 7) ~/ 8 ||
      ascii.decode(map.sublist(0, 4), allowInvalid: true) != 'MEMD') {
    throw const FormatException('Nieznany układ pamięci miernika.');
  }
  bool used(int cell, int slot) {
    final bit = cell * _slots + slot;
    return map[_header + bit ~/ 8] & (1 << (bit % 8)) != 0;
  }

  final cells = [
    for (var c = 0; c < _cells; c++)
      if (List.generate(_slots, (s) => s).any((s) => used(c, s))) c,
  ];
  if (cells.isEmpty) {
    throw const FormatException('Nieznany układ pamięci miernika.');
  }

  final circuits = <Circuit>[];
  DateTime? first;
  var unknown = 0;
  for (final (n, cell) in cells.indexed) {
    progress?.call(n / cells.length);
    final r = ByteData.sublistView(
      await meter.fetch('measures.arch', _header + cell * _record, _record),
    );
    final when = ByteData.sublistView(
      await meter.fetch('measdate.arch', _header + cell * _dates, _dates),
    );
    final known = [_loop, _rcd, _iso].where((s) => used(cell, s)).toList();
    for (var s = 0; s < _slots; s++) {
      if (used(cell, s) && !known.contains(s)) unknown++;
    }
    if (known.isEmpty) continue;
    // ten sam znak co przy imporcie `.val6`, więc punkty się nie powtórzą
    final times = [
      for (final s in known) meterTime(when.getUint32(s * 4, Endian.little)),
    ];
    final c = Circuit(
      id: 'mpi-1-${cell + 1}-${times.first?.millisecondsSinceEpoch ?? 0}',
      name: 'Pomiar 1/${cell + 1}',
      rcdType: '',
    );
    for (final t in times.nonNulls) {
      if (first == null || t.isBefore(first)) first = t;
    }
    if (used(cell, _loop)) {
      final z = _float(r, 54);
      if (z != null) c.zs = double.parse(z.toStringAsFixed(2));
    }
    if (used(cell, _rcd)) {
      final idn = r.getUint16(84, Endian.little);
      if (const [10, 30, 100, 300, 500, 1000].contains(idn)) c.rcdMa = idn;
      final time = _float(r, 154), trip = _float(r, 178);
      if (time != null) c.rcdTime = (time * 1000).roundToDouble();
      if (trip != null)
        c.rcdTrip = double.parse((trip * 1000).toStringAsFixed(1));
      if (time == null && trip == null) {
        c.note = 'Wyniku RCD nie udało się odczytać: sprawdź w mierniku.';
      }
    }
    if (used(cell, _iso)) {
      for (final (pair, at) in const [
        ('L-N', 314),
        ('L-PE', 322),
        ('N-PE', 330),
      ]) {
        final v = _insulation(_float(r, at));
        if (v != null) c.iso[pair] = v;
      }
      final u = _float(r, 318);
      if (u != null) c.testVoltage = u > 750 ? 1000 : (u > 375 ? 500 : 250);
    }
    circuits.add(c);
  }
  progress?.call(1);
  return SonelImport(
    circuits,
    first,
    serial.substring(0, min(serial.length, 20)),
    const [],
    notes: [
      if (others.isNotEmpty)
        'Pomiarów z banków ${others.join(', ')} jeszcze nie umiem czytać.',
      if (unknown > 0)
        'Pominięto pomiary innych rodzajów: $unknown. Weź je z pliku .val6.',
    ],
  );
}
