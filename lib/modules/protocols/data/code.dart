import 'package:obwod/modules/protocols/data/protocols.dart';

const _mark = 'obwod-protokol:';

/// Treść kodu QR na protokole. Czyta ją każdy aparat (bez danych klienta),
/// a program po ostatniej linii otwiera cały protokół.
String protocolCode(Protocol p, {required String date}) => [
  'Obwód · protokół ${p.number}'.trim(),
  'Data pomiarów: $date',
  if (p.nextDate.isNotEmpty) 'Następne badanie: ${p.nextDate}',
  'Wynik: ${p.verdict.label}',
  '$_mark${p.id}',
].join('\n');

/// Numer protokołu z zeskanowanego tekstu albo null, gdy to inny kod.
String? protocolIdFrom(String scanned) {
  final at = scanned.indexOf(_mark);
  if (at < 0) return null;
  final id = scanned.substring(at + _mark.length).split(RegExp(r'\s')).first;
  return id.isEmpty ? null : id;
}
