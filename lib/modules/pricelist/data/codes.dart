import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';

/// Jeden materiał może mieć wiele kodów: kreski z opakowań, symbole z
/// hurtowni, kody QR. Trzymane w jednym polu, rozdzielone średnikami.
/// `kod*100` to opakowanie zbiorcze po 100 jednostek, a `~nazwa` to
/// zapamiętana nazwa z paragonu.
typedef ItemCode = ({String code, int pack});

final _pack = RegExp(r'^(.+)\*(\d{1,5})$');

List<ItemCode> codesOf(String field) => [
  for (final part in field.split(';'))
    if (part.trim().isNotEmpty && !part.trim().startsWith('~'))
      switch (_pack.firstMatch(part.trim())) {
        final m? when int.parse(m[2]!) > 0 => (
          code: m[1]!,
          pack: int.parse(m[2]!),
        ),
        _ => (code: part.trim(), pack: 1),
      },
];

/// Materiał o tym kodzie i liczba sztuk w opakowaniu z tym kodem.
({PriceItem item, int pack})? findCode(Iterable<PriceItem> items, String code) {
  final wanted = code.trim().toUpperCase();
  if (wanted.isEmpty) return null;
  for (final item in items) {
    for (final c in codesOf(item.code)) {
      if (c.code.toUpperCase() == wanted) return (item: item, pack: c.pack);
    }
  }
  return null;
}

String _alias(String name) =>
    fold(name).replaceAll(';', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Materiał, do którego przypisano wcześniej tę nazwę z paragonu.
PriceItem? findAlias(Iterable<PriceItem> items, String name) {
  final wanted = '~${_alias(name)}';
  return items
      .where((i) => i.code.split(';').any((p) => p.trim() == wanted))
      .firstOrNull;
}

/// Dopisuje kod, jeśli materiał go jeszcze nie ma.
String addCode(String field, String code, {int pack = 1}) {
  final clean = code.replaceAll(';', '').trim();
  if (clean.isEmpty ||
      codesOf(field).any((c) => c.code.toUpperCase() == clean.toUpperCase())) {
    return field;
  }
  final entry = pack > 1 ? '$clean*$pack' : clean;
  return field.trim().isEmpty ? entry : '$field; $entry';
}

String addAlias(String field, String name) {
  final entry = '~${_alias(name)}';
  if (entry.length < 3 || field.split(';').any((p) => p.trim() == entry)) {
    return field;
  }
  return field.trim().isEmpty ? entry : '$field; $entry';
}
