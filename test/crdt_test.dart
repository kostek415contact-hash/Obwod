import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/boards/data/boards.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/data/crdt/change_log.dart';
import 'package:obwod/modules/sync/data/crdt/fields.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';
import 'package:obwod/modules/sync/data/documents.dart';

const _start = 1800000000000;
var _time = _start;

ChangeLog _device(String name) =>
    ChangeLog(HlcClock(name, wall: () => _time += 10), author: name);

ChangeLog _skewed(String name, int shift) =>
    ChangeLog(HlcClock(name, wall: () => (_time += 10) + shift), author: name);

/// Wymiana wszystkich zmian, każdy dostaje je w innej kolejności i z
/// powtórzeniami, także po drodze przez zapis JSON.
void _exchange(List<ChangeLog> devices, [int seed = 1]) {
  final random = Random(seed);
  final all = [for (final d in devices) ...d.changes];
  for (final d in devices) {
    final wire = [
      for (final c in [...all, ...all.take(all.length ~/ 3)])
        Change.fromJson(
          jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>,
        ),
    ]..shuffle(random);
    while (wire.isNotEmpty) {
      final n = min(1 + random.nextInt(50), wire.length);
      d.add(wire.sublist(0, n));
      wire.removeRange(0, n);
    }
  }
}

Map<String, String> _state(ChangeLog log) => {
  for (final (kind, rid) in log.records)
    '$kind $rid': log.doc(kind, rid)!.canonical,
  for (final c in log.collisions())
    '! ${c.kind} ${c.rid} ${c.field}':
        '${c.value} ${(c.others.map((o) => o.value).toList()..sort())}',
};

void _same(List<ChangeLog> devices) {
  for (final d in devices.skip(1)) {
    expect(_state(d), _state(devices.first));
  }
}

Doc _client(String name, [String phone = '']) =>
    Doc({'name': name, 'phone': phone, 'address': ''});

Doc _quote(List<Map<String, dynamic>> lines) =>
    Doc({'title': 'W', 'lines': lines});
Map<String, dynamic> _line(String id, {int price = 100, int qty = 1}) => {
  'id': id,
  'name': 'poz $id',
  'price': price,
  'qty': qty,
};

Doc _protocol(
  List<Map<String, dynamic>> circuits, {
  Map<String, String> forms = const {},
  List<String> pictures = const [],
  String state = '',
}) => Doc({
  'title': 'P',
  'data': jsonEncode({
    'circuits': circuits,
    if (forms.isNotEmpty) 'forms': forms,
    if (pictures.isNotEmpty) 'pictures': pictures,
    if (state.isNotEmpty) 'protocolState': state,
  }),
});
Map<String, dynamic> _circuit(String id, {double? zs, String note = ''}) => {
  'id': id,
  'name': 'obw $id',
  'zs': zs,
  'iso': <String, String>{},
  'note': note,
};

Map<String, dynamic> _inside(ChangeLog log, String kind, String rid) =>
    jsonDecode(log.doc(kind, rid)!.data['data'] as String)
        as Map<String, dynamic>;

List<String> _ids(Object? list) => [
  for (final x in list! as List) (x as Map)['id'] as String,
];

void main() {
  test('zegar nie cofa się, a stały zapis zachowuje kolejność', () {
    var wall = 5000;
    final clock = HlcClock('a', wall: () => wall);
    final first = clock.next();
    wall = 4000;
    final second = clock.next();
    expect(second.compareTo(first), greaterThan(0));
    expect(Hlc.parse('$second').toString(), '$second');
    clock.see('${const Hlc(9000, 3, 'b-z-myślnikiem')}');
    expect(clock.next().compareTo(const Hlc(9000, 3, 'zzz')), greaterThan(0));
  });

  test('ostrzeżenia o źle ustawionym zegarze', () {
    var wall = _start;
    final clock = HlcClock('a', wall: () => wall);
    clock.next();
    expect(
      clock.warning(serverTime: DateTime.fromMillisecondsSinceEpoch(wall)),
      isNull,
    );
    expect(
      clock.warning(
        serverTime: DateTime.fromMillisecondsSinceEpoch(wall - 3600000),
      ),
      contains('spieszy się o około 60 min'),
    );
    clock.see('${Hlc(_start + 86400000, 0, 'b')}');
    expect(clock.warning(), contains('z przyszłości'));
  });

  test('różne pola przechodzą obie, to samo pole wygrywa nowsze i jest '
      'do sprawdzenia', () {
    final a = _device('a'), b = _device('b');
    a.record('client', 'k', _client('Jan', '111'));
    _exchange([a, b]);
    a.record('client', 'k', _client('Janusz', '111'));
    b.record('client', 'k', _client('Jan', '222'));
    _exchange([a, b]);
    _same([a, b]);
    expect(a.doc('client', 'k')!.data['name'], 'Janusz');
    expect(a.doc('client', 'k')!.data['phone'], '222');
    expect(a.collisions(), isEmpty);

    a.record('client', 'k', _client('Janusz', '333'));
    b.record('client', 'k', _client('Janusz', '444'));
    _exchange([a, b]);
    _same([a, b]);
    final c = a.collisions().single;
    expect([c.value, c.others.single.value], ['"444"', '"333"']);

    // przywrócenie odłożonej wartości rozstrzyga wszędzie
    a.resolve(c, c.others.single.value);
    _exchange([a, b]);
    _same([a, b]);
    expect(b.doc('client', 'k')!.data['phone'], '333');
    expect(b.collisions(), isEmpty);
  });

  test('zmiana po zobaczeniu cudzej nie jest kolizją, ta sama wartość też', () {
    final a = _device('a'), b = _device('b');
    a.record('client', 'k', _client('Jan'));
    _exchange([a, b]);
    b.record('client', 'k', _client('Ola'));
    _exchange([a, b]);
    a.record('client', 'k', _client('Ala'));
    _exchange([a, b]);
    expect(a.collisions(), isEmpty);
    a.record('client', 'k', _client('Ewa'));
    b.record('client', 'k', _client('Ewa'));
    _exchange([a, b]);
    expect(b.collisions(), isEmpty);
    // bez zmiany treści nie powstaje żadna zmiana
    expect(a.record('client', 'k', _client('Ewa')), isEmpty);
  });

  test(
    'pozycje list: dodane, usunięte i przestawione na różnych urządzeniach',
    () {
      final a = _device('a'), b = _device('b'), c = _device('c');
      a.record('quote', 'w', _quote([_line('1'), _line('2'), _line('3')]));
      _exchange([a, b, c]);
      a.record('quote', 'w', _quote([_line('1'), _line('3'), _line('4')]));
      b.record(
        'quote',
        'w',
        _quote([_line('3'), _line('1'), _line('2'), _line('5')]),
      );
      c.record(
        'quote',
        'w',
        _quote([_line('1', qty: 7), _line('2'), _line('3')]),
      );
      _exchange([a, b, c]);
      _same([a, b, c]);
      final lines = a.doc('quote', 'w')!.data['lines'] as List;
      // przestawienie zostaje, a dwie dopisane naraz stoją za nim (ich
      // wzajemna kolejność jest dowolna, ale wszędzie ta sama)
      expect(_ids(lines).take(2), ['3', '1']);
      expect(_ids(lines).skip(2), unorderedEquals(['4', '5']));
      expect((lines[1] as Map)['qty'], 7);
      expect(a.collisions(), isEmpty);
      // usuniętą pozycję można przywrócić
      a.record(
        'quote',
        'w',
        _quote([...lines.cast<Map<String, dynamic>>(), _line('2')]),
      );
      expect(_ids(a.doc('quote', 'w')!.data['lines']), [..._ids(lines), '2']);
    },
  );

  test('pomiary i wiersze tabel łączą się pole po polu', () {
    final a = _device('a'), b = _device('b');
    a.record('protocol', 'p', _protocol([_circuit('1')]));
    _exchange([a, b]);
    a.record(
      'protocol',
      'p',
      _protocol(
        [_circuit('1', zs: 0.4)],
        forms: {'earth.row.x.ra': '12'},
        pictures: ['zdjA'],
      ),
    );
    b.record(
      'protocol',
      'p',
      _protocol(
        [_circuit('1', note: 'luźny zacisk'), _circuit('2', zs: 1.1)],
        forms: {'earth.row.y.ra': '30'},
        pictures: ['zdjB'],
      ),
    );
    _exchange([a, b]);
    _same([a, b]);
    final data = _inside(a, 'protocol', 'p');
    final first = (data['circuits'] as List).first as Map;
    expect([first['zs'], first['note']], [0.4, 'luźny zacisk']);
    expect(_ids(data['circuits']), ['1', '2']);
    expect((data['forms'] as Map).keys, ['earth.row.x.ra', 'earth.row.y.ra']);
    expect(data['pictures'], unorderedEquals(['zdjA', 'zdjB']));
    expect(a.collisions(), isEmpty);

    // dwa różne wyniki tego samego pomiaru zawsze są do sprawdzenia
    a.record('protocol', 'p', _with(a, (c) => c['zs'] = 0.5));
    b.record('protocol', 'p', _with(b, (c) => c['zs'] = 0.9));
    _exchange([a, b]);
    _same([a, b]);
    expect(segments(a.collisions().single.field).last, 'zs');
  });

  test('usunięcie ostatniego zdjęcia i całej listy się zapisuje', () {
    final a = _device('a'), b = _device('b');
    a.record('protocol', 'p', _protocol([], pictures: ['z']));
    _exchange([a, b]);
    b.record('protocol', 'p', _protocol([]));
    _exchange([a, b]);
    _same([a, b]);
    expect(_inside(a, 'protocol', 'p').containsKey('pictures'), isFalse);
  });

  test('usunięcie nie gubi tego, co ktoś w tym czasie wpisał', () {
    final a = _device('a'), b = _device('b');
    a.record('protocol', 'p', _protocol([_circuit('1'), _circuit('2')]));
    _exchange([a, b]);
    a.record('protocol', 'p', _protocol([_circuit('2')]));
    b.record(
      'protocol',
      'p',
      _protocol([_circuit('1', zs: 0.7), _circuit('2')]),
    );
    _exchange([a, b]);
    _same([a, b]);
    expect(_ids(_inside(a, 'protocol', 'p')['circuits']), ['2']);
    final c = a.collisions().single;
    expect(segments(c.field).last, deletedMark);
    // przywrócenie oddaje obwód razem z pomiarem
    b.resolve(b.collisions().single, 'false');
    _exchange([a, b]);
    _same([a, b]);
    final circuits = _inside(a, 'protocol', 'p')['circuits'] as List;
    expect((circuits.first as Map)['zs'], 0.7);
    expect(a.collisions(), isEmpty);

    // cały rekord: tak samo, a potwierdzone usunięcie zamyka sprawę
    a.record('protocol', 'p', Doc({}, deleted: true));
    b.record('protocol', 'p', _with(b, (x) => x['zs'] = 0.8));
    _exchange([a, b]);
    _same([a, b]);
    expect(a.doc('protocol', 'p')!.deleted, isTrue);
    a.resolve(a.collisions().single, 'true');
    _exchange([a, b]);
    expect(b.collisions(), isEmpty);
    expect(b.doc('protocol', 'p')!.deleted, isTrue);

    // usunięcie po zobaczeniu zmian nie jest kolizją
    a.record('client', 'k', _client('Jan'));
    _exchange([a, b]);
    b.record('client', 'k', Doc({}, deleted: true));
    _exchange([a, b]);
    expect(a.collisions(), isEmpty);
  });

  test('do zatwierdzonego protokołu nic samo nie wchodzi', () {
    final a = _device('a'), b = _device('b');
    final circuits = [_circuit('2', zs: 1), _circuit('1', zs: 2)];
    a.record('protocol', 'p', _protocol(circuits));
    _exchange([a, b]);
    a.record('protocol', 'p', _protocol(circuits, state: 'approved'));
    b.record(
      'protocol',
      'p',
      _protocol([
        _circuit('2', zs: 9),
        _circuit('1', zs: 2),
        _circuit('3', zs: 3),
      ]),
    );
    _exchange([a, b]);
    _same([a, b]);
    var list = _inside(b, 'protocol', 'p')['circuits'] as List;
    expect(_ids(list), ['2', '1']);
    expect((list.first as Map)['zs'], 1);
    final held = b.collisions().map((c) => segments(c.field).last);
    expect(held, contains('zs'));
    expect(held, contains(deletedMark));

    // własna zmiana zatwierdzonego (np. podpis) jest widoczna, a cudze dalej
    // czekają
    final signed = _inside(a, 'protocol', 'p')..['signature'] = 'podpis';
    a.record('protocol', 'p', Doc({'title': 'P', 'data': jsonEncode(signed)}));
    _exchange([a, b]);
    _same([a, b]);
    expect(_inside(b, 'protocol', 'p')['signature'], 'podpis');
    expect(_ids(_inside(b, 'protocol', 'p')['circuits']), ['2', '1']);

    // po cofnięciu zatwierdzenia odłożone wpisy wchodzą
    a.record('protocol', 'p', _protocol(circuits));
    _exchange([a, b]);
    _same([a, b]);
    list = _inside(a, 'protocol', 'p')['circuits'] as List;
    expect(_ids(list), ['2', '1', '3']);
    expect((list.first as Map)['zs'], 9);
  });

  test('ruchy magazynu z dwóch urządzeń się sumują', () {
    final a = _device('a'), b = _device('b');
    a.record('stock', 's1', Doc({'item_id': 'i', 'qty': 5}));
    b.record('stock', 's2', Doc({'item_id': 'i', 'qty': -2}));
    _exchange([a, b]);
    _same([a, b]);
    expect(
      a.records.fold<int>(
        0,
        (sum, r) => sum + a.doc(r.$1, r.$2)!.data['qty'] as int,
      ),
      3,
    );
  });

  test('źle ustawiony zegar nie psuje kolejności przyczynowej', () {
    final a = _skewed('a', 86400000), b = _device('b');
    a.record('client', 'k', _client('z przyszłości'));
    _exchange([a, b]);
    b.record('client', 'k', _client('poprawione później'));
    _exchange([a, b]);
    _same([a, b]);
    expect(a.doc('client', 'k')!.data['name'], 'poprawione później');
    expect(b.clock.warning(), isNotNull);
  });

  test(
    '3 urządzenia, długo bez sieci, losowe zmiany: zawsze ten sam wynik',
    () {
      for (var seed = 0; seed < 25; seed++) {
        final random = Random(seed);
        final devices = [_device('a'), _device('b'), _skewed('c', -7200000)];
        for (var step = 0; step < 150; step++) {
          final d = devices[random.nextInt(3)];
          final rid = 'r${random.nextInt(3)}';
          final old = d.doc('quote', rid);
          final lines = [
            ...((old?.data['lines'] ?? const []) as List)
                .cast<Map<String, dynamic>>(),
          ];
          switch (random.nextInt(6)) {
            case 0:
              lines.add(_line('${d.clock.device}$step'));
            case 1 when lines.isNotEmpty:
              lines.removeAt(random.nextInt(lines.length));
            case 2 when lines.isNotEmpty:
              final i = random.nextInt(lines.length);
              lines[i] = {...lines[i], 'price': random.nextInt(5)};
            case 3 when lines.length > 1:
              lines.shuffle(random);
            case 4 when old != null:
              d.record('quote', rid, Doc(old.data, deleted: random.nextBool()));
              continue;
            case 5 when random.nextInt(4) == 0:
              _exchange([devices[0], devices[1]], seed + step);
              continue;
          }
          d.record('quote', rid, _quote(lines));
        }
        _exchange(devices, seed);
        _same(devices);
        // żadna pozycja nie zostaje okrojona
        for (final (kind, rid) in devices[0].records) {
          final lines = devices[0].doc(kind, rid)!.data['lines'] ?? const [];
          for (final line in lines as List) {
            expect((line as Map).keys, ['id', 'name', 'price', 'qty']);
          }
        }
        // czwarte urządzenie dostaje wszystko na raz, od końca
        final late = _device('d')..add(devices[0].changes.toList().reversed);
        expect(_state(late), _state(devices[0]), reason: 'seed $seed');
        expect(late.changes.length, devices[0].changes.length);
      }
    },
  );

  test('prawdziwe rekordy programu rozkładają się i składają bez strat', () {
    final app = AppData(openDatabase(null), '.');
    final client = Client(name: 'Próba');
    app.clients.save(client);
    final protocol = Protocol(clientId: client.id, title: 'Pomiary')
      ..forms['earth.row.x.ra'] = '12'
      ..circuits.addAll([Circuit(name: 'gniazda', zs: 0.5), Circuit()]);
    app.protocols.save(protocol);
    final board = Board(clientId: client.id, name: 'R1')
      ..devices.add(Device(row: 0));
    app.boards.save(board);
    final log = _device('a');
    var seen = 0;
    for (final kind in kinds) {
      for (final e in readDocs(app.db, kind).entries) {
        log.record(kind, e.key, e.value);
        final back = log.doc(kind, e.key)!;
        expect(_plain(back), _plain(e.value), reason: kind);
        // druga rejestracja tego samego nic nie dopisuje
        expect(log.record(kind, e.key, back), isEmpty, reason: kind);
        writeDoc(app.db, kind, e.key, back);
        seen++;
      }
    }
    expect(seen, greaterThanOrEqualTo(3));
  });
}

/// Rekord z poprawionym pierwszym obwodem.
Doc _with(ChangeLog log, void Function(Map<String, dynamic>) edit) {
  final data = _inside(log, 'protocol', 'p');
  edit((data['circuits'] as List).first as Map<String, dynamic>);
  return Doc({'title': 'P', 'data': jsonEncode(data)});
}

/// Do porównania treści: bez różnic w samym zapisie JSON wewnątrz „data”.
String _plain(Doc d) => Doc({
  ...d.data,
  if (d.data['data'] case final String text) 'data': jsonDecode(text),
}, deleted: d.deleted).canonical;
