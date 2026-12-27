/// Kwoty są liczone w groszach, ilości w tysięcznych częściach jednostki.
String formatMoney(int gr) {
  final sign = gr < 0 ? '−' : '';
  final a = gr.abs();
  final zl = (a ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ' ',
  );
  return '$sign$zl,${(a % 100).toString().padLeft(2, '0')} zł';
}

String formatQty(int milli) {
  var s = (milli / 1000).toStringAsFixed(3);
  s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s.replaceAll('.', ',');
}

/// "1 234,5" -> 1234500 przy scale=1000. Zwraca null dla błędnego lub ujemnego.
int? parseDecimal(String text, int scale) {
  final t = text.replaceAll(RegExp(r'\s|zł'), '').replaceAll(',', '.');
  if (!RegExp(r'^\d{1,9}(\.\d+)?$').hasMatch(t)) return null;
  return (double.parse(t) * scale).round();
}

int? parseMoney(String s) => parseDecimal(s, 100);
int? parseQty(String s) => parseDecimal(s, 1000);

/// Wyszukiwanie bez polskich znaków i po fragmentach słów.
String fold(String s) {
  const from = 'ąćęłńóśźż';
  const to = 'acelnoszz';
  var r = s.toLowerCase();
  for (var i = 0; i < from.length; i++) {
    r = r.replaceAll(from[i], to[i]);
  }
  return r;
}

bool matches(String haystack, String query) {
  final h = fold(haystack);
  return fold(query).split(RegExp(r'\s+')).every(h.contains);
}
