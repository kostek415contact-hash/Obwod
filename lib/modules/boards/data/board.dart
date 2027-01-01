import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/boards/data/device.dart';

const _prefixes = {
  'mcb': 'F',
  'rcbo': 'F',
  'rcd': 'RCD',
  'switch': 'Q',
  'spd': 'SPD',
  'other': 'X',
};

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

  /// Różnicówki, za które nie przypisano żadnego obwodu: nie trafiłyby do
  /// pomiarów.
  List<Device> get loneRcds => [
    for (final d in ordered)
      if (d.kind == 'rcd' && !devices.any((x) => x.rcdId == d.id)) d,
  ];

  /// Wyłączniki bez różnicówki stojące za samotną RCD, do następnego aparatu
  /// różnicowego.
  Map<Device, Device> get behindLone {
    final out = <Device, Device>{};
    final lone = loneRcds.toSet();
    Device? rcd;
    for (final d in ordered) {
      if (d.kind == 'rcd') {
        rcd = lone.contains(d) ? d : null;
      } else if (rcd != null && d.kind == 'mcb' && d.rcdId == null && !d.pen) {
        out[d] = rcd;
      }
    }
    return out;
  }

  /// Obwody do protokołu, bez tych, które już w nim są.
  List<Circuit> circuits(Set<String> present) {
    final marks = labels;
    // wyłącznik różnicowy bada się w pierwszym obwodzie za nim
    final tested = <String>{};
    return [
      for (final d in ordered)
        if (d.isCircuit && !present.contains(d.id))
          () {
            final rcd = d.kind == 'rcbo' ? d : byId(d.rcdId);
            return Circuit(
              id: d.id,
              name: d.name,
              symbol: marks[d.id]!,
              maker: d.maker,
              breaker: d.model,
              rcdMaker: rcd?.maker ?? '',
              rcdModel: rcd?.model ?? '',
              pen: d.pen,
              room: name,
              type: d.type,
              amps: d.amps,
              phases: d.poles >= 3 ? 3 : 1,
              rcdMa: rcd?.rcdMa,
              rcdType: rcd == null ? 'AC' : rcd.rcdType,
              selective: rcd?.selective ?? false,
              rcdShared: rcd?.rcdMa != null && !tested.add(rcd!.id),
            );
          }(),
    ];
  }
}
