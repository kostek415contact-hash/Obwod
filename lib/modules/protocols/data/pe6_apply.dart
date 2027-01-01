import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/data/pe6_header.dart';
import 'package:obwod/modules/protocols/data/protocol.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/modules/protocols/data/sets.dart';

/// Jedna rzecz z pliku PE6, którą można wziąć do protokołu.
class Pe6Item {
  Pe6Item(
    this.label,
    this.value,
    this.apply, {
    this.current = '',
    this.selected = true,
  });

  final String label, value;

  /// Co teraz jest w protokole; puste, gdy nic.
  final String current;
  bool selected;
  final Future<void> Function() apply;
}

bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();

/// Rzeczy z pliku inne niż w protokole. Do protokołu bez punktów bierzemy
/// wszystko, do zaczętego tylko to, czego w nim brakuje.
List<Pe6Item> pe6Items(AppData app, Protocol p, Pe6Header h) {
  final fresh = p.circuits.isEmpty;
  final items = <Pe6Item>[];
  void add(String label, String value, String current, void Function() apply) {
    if (value.isEmpty || value == current) return;
    items.add(
      Pe6Item(
        label,
        value,
        () async => apply(),
        current: current,
        selected: fresh || current.isEmpty,
      ),
    );
  }

  if (p.clientId == null && h.clientName.isNotEmpty) {
    items.add(
      Pe6Item(
        'Klient',
        [
          h.clientName,
          h.clientAddress,
          '${h.clientZip} ${h.clientCity}'.trim(),
        ].where((s) => s.isNotEmpty).join(', '),
        () async => p.clientId = _client(app, h).id,
      ),
    );
  }
  add('Adres obiektu', h.place, p.place, () => p.place = h.place);
  add('Numer protokołu', h.number, p.number, () => p.number = h.number);
  add('Nazwa', h.title, p.title, () => p.title = h.title);
  add('Rodzaj badania', h.testKind, p.testKind, () => p.testKind = h.testKind);
  add('Pogoda', h.weather, p.conditions, () => p.conditions = h.weather);
  final date = _date(h.date);
  if (fresh && date != null) {
    add('Data pomiarów', h.date, formatDay(p.createdAt), () {
      p.createdAt = date;
    });
  }
  add('Następne badanie', h.nextDate, p.nextDate, () {
    p.nextDate = h.nextDate;
  });

  final files = ProtocolFiles(app.directory, app.settings);
  for (final (role, label, person) in [
    ('inspector', 'Pomiarowiec', h.inspector),
    ('supervisor', 'Sprawdzający', h.supervisor),
  ]) {
    if (person == null) continue;
    final current = role == 'inspector' ? p.inspector : p.supervisor;
    final cert = p.text('${role}Cert');
    if (_same(person.name, current) && person.cert == cert) continue;
    items.add(
      Pe6Item(
        label,
        [
          person.name,
          person.cert,
          if (person.scan != null) 'ze skanem świadectwa',
        ].where((s) => s.isNotEmpty).join(', '),
        () => _person(app, files, p, role, person),
        current: current,
        selected: fresh || current.isEmpty || _same(person.name, current),
      ),
    );
  }

  final serial = p.text('meterSerial');
  if (h.meterSerial.isNotEmpty && h.meterSerial != serial) {
    items.add(
      Pe6Item(
        'Miernik',
        '${h.meter}, nr ${h.meterSerial}'
            '${h.meterScan == null ? '' : ', ze świadectwem wzorcowania'}',
        () => _meter(app, files, p, h),
        current: serial.isEmpty ? '' : '${p.meter}, nr $serial',
        selected: fresh || serial.isEmpty,
      ),
    );
  }

  final norms = h.norms.join('\n');
  if (norms.isNotEmpty && norms != p.norms) {
    // program ma własny, nowszy wykaz, więc ten tylko na życzenie
    items.add(
      Pe6Item(
        'Normy i akty prawne',
        'wykaz z PE6, pozycji: ${h.norms.length}',
        () async => p.norms = norms,
        current: 'obecny wykaz zostanie zastąpiony',
        selected: false,
      ),
    );
  }
  return items;
}

int? _date(String text) {
  final m = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})$').firstMatch(text);
  return m == null
      ? null
      : DateTime(
          int.parse(m[3]!),
          int.parse(m[2]!),
          int.parse(m[1]!),
          12,
        ).millisecondsSinceEpoch;
}

/// Klient o tej nazwie z tej miejscowości albo nowy.
Client _client(AppData app, Pe6Header h) {
  final known = app.clients.all().where(
    (c) =>
        _same(c.name, h.clientName) &&
        (c.city.isEmpty || h.clientCity.isEmpty || _same(c.city, h.clientCity)),
  );
  if (known.isNotEmpty) return known.first;
  final c = Client(
    name: h.clientName,
    address: h.clientAddress,
    zip: h.clientZip,
    city: h.clientCity,
  );
  app.clients.save(c);
  return c;
}

/// Wpisuje osobę do protokołu i do „Danych do protokołów”, bo tylko stamtąd
/// skan świadectwa trafia na wydruk.
Future<void> _person(
  AppData app,
  ProtocolFiles files,
  Protocol p,
  String role,
  Pe6Person person,
) async {
  var saved = people(
    app,
    role,
  ).where((x) => _same(x.name, person.name)).firstOrNull;
  if (saved == null) {
    saved = (name: person.name, cert: person.cert, valid: '');
    if (app.settings.get('proto.$role').isEmpty) {
      app.settings.set('proto.${role}Gone', '');
      app.settings.set('proto.$role', saved.name);
      app.settings.set('proto.${role}Cert', saved.cert);
      app.settings.set('proto.${role}Valid', '');
    } else {
      savePerson(app, role, saved);
    }
  }
  usePerson(p, role, saved);
  final main = app.settings.get('proto.$role') == saved.name;
  final id = main ? '' : personScan(role, saved.name);
  await _scan(files, roleLetters[role]!, id, person.scan);
}

Future<void> _meter(
  AppData app,
  ProtocolFiles files,
  Protocol p,
  Pe6Header h,
) async {
  final mainSerial = app.settings.get('proto.meterSerial');
  var saved = meters(app).where((m) => m.serial == h.meterSerial).firstOrNull;
  var main = mainSerial == h.meterSerial;
  if (main) {
    saved ??= (
      name: app.settings.get('proto.meter'),
      serial: mainSerial,
      calibration: app.settings.get('proto.meterCalibration'),
    );
  } else if (saved == null) {
    saved = (name: h.meter, serial: h.meterSerial, calibration: '');
    if (mainSerial.isEmpty) {
      main = true;
      app.settings.set('proto.meter', saved.name);
      app.settings.set('proto.meterSerial', saved.serial);
    } else {
      saveMeter(app, saved);
    }
  }
  // termin wzorcowania innego egzemplarza nie może tu zostać
  useMeter(p, saved);
  final id = main ? '' : meterScanId(saved.serial);
  await _scan(files, 'W', id, h.meterScan);
}

/// Dodanego wcześniej skanu nie nadpisujemy.
Future<void> _scan(
  ProtocolFiles files,
  String letter,
  String id,
  List<int>? bytes,
) async {
  if (bytes == null || files.scan(letter, id).existsSync()) return;
  try {
    await files.setScan(letter, bytes, id);
  } on FormatException {
    // w pliku leży coś innego niż PDF albo zdjęcie
    return;
  }
}
