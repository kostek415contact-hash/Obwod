import 'dart:convert';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/data/crdt/fields.dart';
import 'package:obwod/modules/sync/data/crdt/hlc.dart';
import 'package:obwod/modules/sync/data/documents.dart';

const kindNames = {
  'client': 'Klient',
  'item': 'Cennik',
  'quote': 'Wycena',
  'protocol': 'Protokół',
  'shopping': 'Zakupy',
  'visit': 'Opis pracy',
  'board': 'Rozdzielnica',
  'payment': 'Wpłata',
  'job': 'Zlecenie',
  'stock': 'Magazyn',
  'photo': 'Zdjęcie',
  'company': 'Dane firmy',
  'preset': 'Zestaw punktów lub miernik',
};

const _fields = {
  'name': 'nazwa',
  'title': 'tytuł',
  'phone': 'telefon',
  'address': 'adres',
  'email': 'e-mail',
  'zip': 'kod pocztowy',
  'city': 'miejscowość',
  'notes': 'notatki',
  'note': 'notatka',
  'price': 'cena',
  'buy_price': 'cena zakupu',
  'unit': 'jednostka',
  'code': 'kod',
  'qty': 'ilość',
  'min_qty': 'stan minimalny',
  'amount': 'kwota',
  'cost': 'koszt',
  'day': 'dzień',
  'time': 'godzina',
  'worker': 'pracownik',
  'done': 'zrobione',
  'text': 'opis',
  'value': 'wartość',
  'draft': 'szkic',
  'vat': 'VAT',
  'discount_percent': 'rabat %',
  'discount_amount': 'rabat kwotowy',
  'client_id': 'klient',
  'signature': 'podpis',
  'room': 'pomieszczenie',
  'created_at': 'data utworzenia',
  'zs': 'Zs',
  'protocolState': 'stan protokołu',
};

const _lists = {
  'lines': 'pozycja',
  'circuits': 'obwód',
  'devices': 'aparat',
  'pictures': 'zdjęcie w protokole',
  'attachments': 'załącznik',
};

const _money = {'price', 'buy_price', 'amount', 'discount_amount'};
const _milli = {'qty', 'min_qty'};

/// Nazwa rekordu do pokazania: z tabel albo pusta.
String recordName(AppData app, String kind, String rid) {
  if (kind == 'company') return '';
  final doc = readDocs(app.db, kind)[rid];
  final d = doc?.data;
  return d == null ? '' : docName(app, d);
}

/// Nazwa wpisu, a gdy jej nie ma, klient i dzień.
String docName(AppData app, Map<String, dynamic> d) {
  final name = '${d['name'] ?? d['title'] ?? d['text'] ?? ''}';
  if (name.isNotEmpty) return name;
  final at = d['created_at'];
  return [
    ?app.clients.byId(d['client_id'] as String?)?.name,
    if (at is int) formatDay(at),
  ].join(', ');
}

/// Czego dotyczy pole, np. „obwód Kuchnia, Zs”.
String fieldName(AppData app, String kind, String rid, String field) {
  final s = segments(field);
  final words = <String>[];
  for (var i = 0; i < s.length; i++) {
    final part = s[i];
    if (part == 'data' && i == 0 && s.length > 1) continue;
    if (part is String && _lists.containsKey(part)) {
      final item = i + 1 < s.length && s[i + 1] is List
          ? _itemName(app, kind, rid, part, (s[i + 1] as List).single as String)
          : '';
      words.add('${_lists[part]} $item'.trim());
      i++;
    } else if (part is String) {
      words.add(_fields[part] ?? part);
    }
  }
  return words.join(', ');
}

String _itemName(AppData app, String kind, String rid, String list, String id) {
  var data = readDocs(app.db, kind)[rid]?.data;
  if (data == null) return '';
  if (data['data'] is String) {
    data = jsonDecode(data['data'] as String) as Map<String, dynamic>;
  }
  final items = data[list];
  if (items is! List) return '';
  for (final item in items) {
    if (item is Map && item['id'] == id) return '${item['name'] ?? ''}';
  }
  return '';
}

/// Wartość pola po ludzku.
String valueWords(String field, String value) {
  final s = segments(field);
  if (s.last == deletedMark) return value == 'true' ? 'usunięte' : 'jest';
  if (value.isEmpty) return 'puste';
  final v = jsonDecode(value);
  final key = s.last;
  if (v == null || v == '') return 'puste';
  if (v is int && _money.contains(key)) return formatMoney(v);
  if (v is int && _milli.contains(key)) return formatQty(v);
  if (v is int && (key == 'day' || key == 'created_at')) return formatDay(v);
  if (key == 'done' || key == 'draft') {
    return v == 1 || v == true ? 'tak' : 'nie';
  }
  if (key == 'signature') return 'podpis';
  // logo firmy
  if (v is String && v.length > 1000 && !v.contains(' ')) return 'obraz';
  final text = '$v';
  return text.length > 60 ? '${text.substring(0, 60)}…' : text;
}

/// Znaczniki budowy rekordu nie są zmianą, którą warto pokazywać.
bool worthShowing(Change c) {
  final s = segments(c.field);
  if (s.last == deletedMark) return c.value == 'true';
  // puste pola nowego wpisu to nie zmiana
  if (c.base.isEmpty && const ['', '""', 'null'].contains(c.value)) {
    return false;
  }
  return s.last is String && s.last != 'id';
}

String changeWhen(Change c) {
  final d = DateTime.fromMillisecondsSinceEpoch(Hlc.parse(c.hlc).time);
  String two(int n) => '$n'.padLeft(2, '0');
  return '${two(d.day)}.${two(d.month)}, ${two(d.hour)}:${two(d.minute)}';
}

String changeWho(AppData app, Change c) =>
    c.device == app.sync.device ? 'to urządzenie' : c.author.split('@').first;
