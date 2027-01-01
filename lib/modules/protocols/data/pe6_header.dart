import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

/// Osoba z PE6: imię i nazwisko, numer świadectwa i jego skan.
typedef Pe6Person = ({String name, String cert, Uint8List? scan});

/// Wszystko z pliku PE6 poza pomiarami i oględzinami. Czego w pliku nie ma,
/// zostaje puste.
class Pe6Header {
  String number = '', title = '', testKind = '', weather = '', place = '';
  String date = '', nextDate = '';
  String clientName = '', clientAddress = '', clientZip = '', clientCity = '';
  Pe6Person? inspector, supervisor;
  String meter = '', meterSerial = '';
  Uint8List? meterScan;

  /// Normy i akty prawne włączone w PE6.
  List<String> norms = const [];
}

final _address = RegExp(r'^(.*?)[,\s]+(\d{2}-\d{3})\s+(.+)$');

String _clean(Object? v) => '${v ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();

Pe6Header readPe6Header(Database db, Set<String> tables) {
  final header = Pe6Header();
  // starsze wersje PE6 mogą nie mieć części tabel: reszta importu działa dalej
  void part(String table, void Function() read) {
    if (!tables.contains(table)) return;
    try {
      read();
    } on SqliteException {
      return;
    }
  }

  part('SettingShortString', () => _texts(db, header));
  final scans = <({String key, String about, Uint8List bytes})>[];
  part('ZASOBY', () {
    for (final r in db.select(
      'SELECT ZAS_Key, ZAS_Name, ZAS_Description, ZAS_Value FROM ZASOBY '
      "WHERE ZAS_Key LIKE 'uprawnienia%' OR ZAS_Key LIKE 'swiadectwo%'",
    )) {
      if (r['ZAS_Value'] case final Uint8List bytes) {
        scans.add((
          key: '${r['ZAS_Key']}',
          about: '${r['ZAS_Name']} ${r['ZAS_Description']}',
          bytes: bytes,
        ));
      }
    }
  });
  // skan przypisujemy tylko po numerze, który sam w sobie wymienia
  Uint8List? scan(String key, String number) => number.isEmpty
      ? null
      : scans
            .where((s) => s.key.startsWith(key) && s.about.contains(number))
            .firstOrNull
            ?.bytes;

  part('SettingShortTable', () {
    List<Row> entries(String key) => db.select(
      'SELECT * FROM SettingShortTable WHERE SET_Key=? ORDER BY rowid',
      [key],
    );
    // kolumny: imię, nazwisko, adres, numer świadectwa, funkcja
    for (final r in entries('INSTALATORZY')) {
      final name = _clean('${r['SET_Value1']} ${r['SET_Value2']}');
      if (name.isEmpty) continue;
      final cert = _clean(r['SET_Value4']);
      final person = (name: name, cert: cert, scan: scan('uprawnienia', cert));
      final role = _clean(r['SET_Value5']).toLowerCase();
      if (role.startsWith('pomiar')) header.inspector ??= person;
      if (role.startsWith('sprawdz')) header.supervisor ??= person;
    }
    // kolumny: producent, model, numer seryjny
    final meter = entries('MIERNIKI').firstOrNull;
    if (meter == null) return;
    final maker = _clean(meter['SET_Value1']);
    header.meter = _clean(
      '${maker.toUpperCase().startsWith('SONEL') ? 'Sonel' : maker} '
      '${_clean(meter['SET_Value2'])}',
    );
    header.meterSerial = _clean(meter['SET_Value3']);
    header.meterScan = scan('swiadectwo', header.meterSerial);
  });
  part('AktyPrawne', () {
    header.norms = [
      for (final r in db.select(
        'SELECT AKT_Text FROM AktyPrawne WHERE AKT_Using=1 ORDER BY rowid',
      ))
        if (_clean(r['AKT_Text']) case final text when text.isNotEmpty) text,
    ];
  });
  return header;
}

void _texts(Database db, Pe6Header header) {
  final values = {
    for (final r in db.select(
      'SELECT SET_Key, SET_Value FROM SettingShortString '
      "WHERE SET_Key LIKE 'ProtocolClassMainSettings.%'",
    ))
      '${r['SET_Key']}'.split('.').last: _clean(r['SET_Value']),
  };
  String v(String key) => values[key] ?? '';
  header
    ..number = v('NumerProtokoluValue')
    ..title = v('TytulProtokolu')
    ..weather = v('Pogoda')
    ..place = v('Obiekt')
    ..date = v('DataPomiarow')
    ..nextDate = v('DataKolejnychPomiarow');
  final reason = v('PrzyczynaPomiarow').toLowerCase();
  header.testKind = reason.contains('okresow')
      ? 'okresowe'
      : reason.contains('odbiorcz')
      ? 'odbiorcze'
      : reason.contains('remon')
      ? 'po remoncie'
      : '';

  // „Właściciel” to nazwa i adres w jednym; adres obiektu pozwala je rozdzielić
  var name = v('Wlasciciel');
  var address = '';
  if (header.place.isNotEmpty && name.endsWith(header.place)) {
    name = name.substring(0, name.length - header.place.length);
    address = header.place;
  }
  header.clientName = name.replaceAll(RegExp(r'[,\s]+$'), '');
  final m = _address.firstMatch(address);
  header
    ..clientAddress = m?[1] ?? address
    ..clientZip = m?[2] ?? ''
    ..clientCity = m?[3] ?? '';
}
