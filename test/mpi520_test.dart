import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/protocols/data/mpi520.dart';

/// Udawany miernik ze zmyślonymi pomiarami, w układzie prawdziwego.
class FakeMeter implements MeterLink {
  FakeMeter({this.banks = const {1: 2}, this.broken = false});

  final Map<int, int> banks;
  final bool broken;
  final written = <List<int>>[];
  List<int> _out = [];
  List<int> _pending = [];

  static List<int> _crc(List<int> b) {
    final c = crc16(b);
    return [...b, c & 0xFF, c >> 8];
  }

  List<int> get _metadata {
    final b = List.filled(883, 0);
    b.setRange(0, 4, ascii.encode('MEMD'));
    // komórka 1: pętla i RCD; komórka 2: izolacja i coś nieznanego
    for (final bit in [2, 3, 7 + 5, 7 + 0]) {
      b[16 + bit ~/ 8] |= 1 << (bit % 8);
    }
    return b;
  }

  List<int> _record(int cell) {
    final d = ByteData(407);
    for (var i = 0; i < 407; i++) {
      d.setUint8(i, 0xFF);
    }
    void put(int at, double v) => d.setFloat32(at, v, Endian.little);
    if (cell == 0) {
      put(54, 0.8149);
      d.setUint16(84, 30, Endian.little);
      put(154, 0.019);
      put(178, 0.0219);
    } else {
      put(314, 8.372e8);
      put(318, 521);
      put(322, 7.1e9);
      put(330, 4.5e8);
    }
    return d.buffer.asUint8List();
  }

  static int _time(int hour, int minute) =>
      2026 | 3 << 12 | 9 << 16 | hour << 21 | minute << 26;

  List<int> _dates(int cell) {
    final d = ByteData(28);
    for (final s in cell == 0 ? [2, 3] : [0, 5]) {
      d.setUint32(s * 4, _time(10, 40 + cell), Endian.little);
    }
    return d.buffer.asUint8List();
  }

  @override
  Future<void> write(List<int> bytes) async {
    written.add(bytes);
    final p = bytes.sublist(1, 1 + bytes[0]);
    final text = latin1.decode(p);
    if (text == 'V') {
      _out = _crc(ascii.encode('MPI520 2.96Ad   '));
    } else if (text.startsWith('KG')) {
      _out = _crc([
        0,
        6,
        0,
        0,
        ...ascii.encode('TEST01'),
        ...List.filled(126, 0),
      ]);
    } else if (text.startsWith('Kl')) {
      _out = _crc([banks[p[2]] ?? 0]);
    } else if (text == 'KHT') {
      _out = [];
      for (var i = 0, n = 0; i < _pending.length; i += 132, n++) {
        final part = _pending.skip(i).take(132).toList();
        final block = _crc([
          0x44, 0, n, 0, part.length, //
          ...part, ...List.filled(132 - part.length, 0),
        ]);
        if (broken) block[10] ^= 1;
        _out.addAll(block);
      }
      _out.addAll(_crc([0x54]));
    } else {
      final ranged = text.startsWith('KHs');
      final d = ByteData.sublistView(Uint8List.fromList(p));
      final at = ranged ? d.getUint32(3, Endian.little) : 0;
      if (text.endsWith('.metadata')) {
        _pending = _metadata;
      } else if (text.endsWith('measures.arch')) {
        _pending = _record((at - 16) ~/ 407);
      } else {
        _pending = _dates((at - 16) ~/ 28);
      }
      final info = ByteData(8)
        ..setUint8(0, 0x53)
        ..setUint32(2, _pending.length, Endian.little)
        ..setUint16(6, (_pending.length / 132).ceil(), Endian.little);
      _out = _crc(info.buffer.asUint8List());
    }
  }

  @override
  Future<List<int>> read(int max) async {
    final n = [max, _out.length, 50].reduce((a, b) => a < b ? a : b);
    final part = _out.sublist(0, n);
    _out = _out.sublist(n);
    return part;
  }

  @override
  Future<void> close() async {}
}

void main() {
  test('ramka ma długość i sumę kontrolną', () {
    expect(meterFrame(ascii.encode('V')), [0x01, 0x56, 0x02, 0x09]);
    expect(meterFrame(ascii.encode('KHT')), [3, 0x4b, 0x48, 0x54, 0x94, 0xe8]);
  });

  test('czyta punkty z pamięci i mówi, czego nie umie', () async {
    final meter = FakeMeter(banks: {1: 2, 2: 4});
    final data = await readMpi520(meter);
    expect(data.serial, 'TEST01');
    expect(data.measuredAt, DateTime(2026, 3, 9, 10, 40));
    final [a, b] = data.circuits;
    expect(a.name, 'Pomiar 1/1');
    expect(a.zs, 0.81);
    expect(a.rcdMa, 30);
    expect(a.rcdTime, 19);
    expect(a.rcdTrip, 21.9);
    expect(a.iso, isEmpty);
    expect(b.zs, isNull);
    expect(b.rcdMa, isNull);
    expect(b.iso, {'L-N': '837', 'L-PE': '>2000', 'N-PE': '450'});
    expect(b.testVoltage, 500);
    expect(data.notes, hasLength(2));
    // wyłącznie polecenia odczytu
    for (final frame in meter.written) {
      expect(
        latin1.decode(frame.sublist(1, frame.length - 2)),
        matches(RegExp('^(V|KG|Kl|KHI|KHs|KHT)', dotAll: true)),
      );
    }
  });

  test('surowe dane mają komórki, a nie mają numeru miernika', () async {
    final meter = FakeMeter();
    final dump = jsonDecode(await dumpMpi520(meter)) as Map<String, dynamic>;
    expect((dump['cells'] as List), hasLength(2));
    expect((dump['cells'] as List).first['record'], hasLength(814));
    expect(jsonEncode(dump), isNot(contains('TEST01')));
    expect(
      meter.written.map((f) => latin1.decode(f.sublist(1, 3))),
      isNot(contains('KG')),
    );
  });

  test('zły bajt, pusta pamięć i cisza dają zrozumiały błąd', () async {
    Matcher says(String text) => throwsA(
      isA<FormatException>().having(
        (e) => e.message,
        'message',
        contains(text),
      ),
    );
    await expectLater(readMpi520(FakeMeter(broken: true)), says('transmisji'));
    await expectLater(
      readMpi520(FakeMeter(banks: {})),
      says('nie ma pomiarów'),
    );
    await expectLater(readMpi520(FakeMeter(banks: {3: 1})), says('bankach 3'));
    await expectLater(readMpi520(_Silent()), says('nie odpowiada'));
  });
}

class _Silent implements MeterLink {
  @override
  Future<void> write(List<int> bytes) async {}
  @override
  Future<List<int>> read(int max) async => const [];
  @override
  Future<void> close() async {}
}
