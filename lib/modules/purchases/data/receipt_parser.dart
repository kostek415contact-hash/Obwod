/// Odczyt pozycji z tekstu paragonu albo faktury (wiersze od góry do dołu).
library;

/// Jedna pozycja tak, jak stoi na dokumencie. Ilość w tysięcznych, pieniądze
/// w groszach.
class DocLine {
  DocLine({
    required this.name,
    required this.qty,
    required this.unit,
    required this.price,
    this.total,
    this.discount = 0,
  });
  String name, unit;
  int qty, price;
  int? total;

  /// Rabat do tej pozycji, w groszach.
  int discount;

  int get computed => (qty * price / 1000).round() - discount;

  /// Cena za jednostkę po rabacie.
  int get unitPrice => discount == 0 ? price : (computed * 1000 / qty).round();

  /// Ilość razy cena zgadza się z wartością z dokumentu (grosz na zaokrąglenie).
  bool get consistent => total == null || (computed - total!).abs() <= 1;

  /// Przyjmij opakowanie z nazwy („100 SZT”) jako tyle sztuk.
  bool split = true;

  /// Ile sztuk kryje jedna pozycja dokumentu.
  int get pack => unit != 'szt.' || !split ? 1 : manualPack ?? packIn(name);

  /// Liczba sztuk w opakowaniu wpisana ręcznie w „Popraw”.
  int? manualPack;

  /// Ilość i cena jednostkowa tak, jak trafią na magazyn.
  int get stockQty => qty * pack;
  int get stockPrice => (unitPrice / pack).round();
}

// skaner czyta „SZT” także jako „SZI”, „SZ1” albo „5ZT”
final _packed = RegExp(
  r'(?<![\d.,/])([1-9][0-9oO]{1,3})\s?[s$5]\s?z\s?[ti1l|](?![a-ząćęłńóśźż])',
  caseSensitive: false,
);

/// Liczba sztuk w opakowaniu zapisana w nazwie, np. „Kołki 100 SZT”; 1, gdy
/// jej nie ma.
int packIn(String name) {
  final digits = _packed.firstMatch(name)?[1]?.replaceAll(RegExp('[oO]'), '0');
  final found = int.tryParse(digits ?? '') ?? 1;
  return found > 1 ? found : 1;
}

class Receipt {
  Receipt(this.lines, this.total);
  final List<DocLine> lines;

  /// SUMA / do zapłaty z dokumentu, jeśli odczytana.
  final int? total;

  int get sum => lines.fold(0, (s, l) => s + (l.total ?? l.computed));
}

// skaner czyta S w „SZT” także jako $ albo 5
const _units = r'([s$5]zt|sztuk|mb|m|kpl|opk|op|opak|kg|l|rol)';
// od tysiąca kwota bywa ze spacją: 1 234,56
const _money = r'(\d{1,3}(?: \d{3})+[.,]\d{2}|\d{1,6}[.,]\d{2})';

/// Paragon: ilość jednostka * cena.
final _times = RegExp(
  '(?<![\\d.,])(\\d{1,5}(?:[.,]\\d{1,3})?)\\s*$_units\\.?\\s*[*x×«=•·]\\s*$_money',
  caseSensitive: false,
);

/// Faktura: nazwa, jednostka i ilość (w dowolnej kolejności), cena, reszta.
final _unitQty = RegExp(
  '^(.*?\\S)\\s+$_units\\.?\\s+(\\d{1,5}(?:[.,]\\d{1,3})?)\\s+$_money(.*)\$',
  caseSensitive: false,
);
final _qtyUnit = RegExp(
  '^(.*?\\S)\\s+(\\d{1,5}(?:[.,]\\d{1,3})?)\\s*$_units\\.?\\s+$_money(.*)\$',
  caseSensitive: false,
);

// litera stawki VAT po kwocie bywa czytana jako cyfra: A jako 4, B jako 8
const _tax = r'\s*[A-G48]?';
final _onlyTotal = RegExp('^$_money$_tax\$');
final _trailing = RegExp('$_money$_tax\\s*\$');
// skaner potrafi przekręcić litery nagłówka, więc wystarczy jedno ze słów
final _start = RegExp(r'P\wRAG[O0]N|F[I1L]SK\wLN', caseSensitive: false);
final _end = RegExp(
  r'^(sprzeda[żz]\s+opod|suma\b|razem\b|do\s+zap[łl]aty|kwota\s+ptu)',
  caseSensitive: false,
);
final _sum = RegExp(
  r'^(suma(?!\s*ptu)|razem\s+do\s+zap[łl]aty|do\s+zap[łl]aty)\D*'
  r'(\d[\d ]*[.,]\d{2})',
  caseSensitive: false,
);

final _discount = RegExp(r'^(rabat|upust|opust)\b', caseSensitive: false);

int _grosze(String s) =>
    (double.parse(s.replaceAll(' ', '').replaceAll(',', '.')) * 100).round();
int _milli(String s) => (double.parse(s.replaceAll(',', '.')) * 1000).round();

String unitName(String raw) => switch (raw.toLowerCase()) {
  'mb' || 'm' => 'm',
  'kg' => 'kg',
  'l' => 'l',
  'kpl' => 'kpl.',
  'op' || 'opk' || 'opak' => 'opak.',
  'rol' => 'rolka',
  _ => 'szt.',
};

/// Typowe pomyłki skanera w nazwach.
String _fixOcr(String s) => s
    .replaceAll('Ö', 'Ó')
    .replaceAll('ö', 'ó')
    // zero na początku słowa z liter to „O”
    .replaceAll(RegExp(r'(?<![\w.,/])0(?=[A-ZĄĆĘŁŃÓŚŹŻ]{3})'), 'O')
    // „A/O.03” to „A/0.03”
    .replaceAll(RegExp(r'/[Oo](?=[.,]\d)'), '/0');

String _cleanName(String s) =>
    _fixOcr(s)
        .replaceFirst(RegExp(r'^\s*\d{1,3}[.)]\s+'), '')
        .replaceFirst(RegExp('\\s+$_units\\.?\\s*\$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

Receipt parseReceipt(List<String> rows) {
  final text = [
    for (final r in rows)
      if (r.trim().isNotEmpty) r.trim(),
  ];
  final header = text.indexWhere(_start.hasMatch);
  final lines = <DocLine>[];
  final pending = <String>[];
  int? total;
  var ended = false;

  for (var i = header + 1; i < text.length; i++) {
    final row = text[i];
    final sum = _sum.firstMatch(row);
    if (sum != null) total ??= _grosze(sum[2]!);
    if (ended || _end.hasMatch(row)) {
      ended = true;
      continue;
    }

    // rabat stoi pod pozycją, której dotyczy
    if (_discount.hasMatch(row)) {
      final amounts = RegExp(_money).allMatches(row);
      if (amounts.isNotEmpty && lines.isNotEmpty) {
        // „-2,00 8,00”: kwota rabatu ma minus, druga to wartość po rabacie
        final minus = RegExp('-\\s*$_money').firstMatch(row);
        final amount = _grosze(minus?[1] ?? amounts.first[1]!);
        final last = lines.last;
        last.discount += amount;
        if (last.total != null) last.total = last.total! - amount;
      }
      pending.clear();
      continue;
    }

    final times = _times.firstMatch(row);
    if (times != null) {
      final name = _cleanName(
        [...pending, row.substring(0, times.start)].join(' '),
      );
      final rest = row.substring(times.end);
      var value = _trailing.firstMatch(rest)?[1];
      // wartość bywa sama w następnym wierszu
      if (value == null && i + 1 < text.length) {
        value = _onlyTotal.firstMatch(text[i + 1])?[1];
        if (value != null) i++;
      }
      pending.clear();
      lines.add(
        DocLine(
          name: name,
          qty: _milli(times[1]!),
          unit: unitName(times[2]!),
          price: _grosze(times[3]!),
          total: value == null ? null : _grosze(value),
        ),
      );
      continue;
    }

    final invoice = _invoiceLine(row, pending);
    if (invoice != null) {
      pending.clear();
      lines.add(invoice);
      continue;
    }

    // sama wartość poprzedniej pozycji
    final alone = _onlyTotal.firstMatch(row);
    if (alone != null) {
      if (lines.isNotEmpty) lines.last.total ??= _grosze(alone[1]!);
      pending.clear();
      continue;
    }
    pending.add(row);
    if (pending.length > 2) pending.removeAt(0);
  }
  return Receipt(lines, total);
}

/// Wiersz faktury. "m 2,90 290,00" i "100 m 2,90" wyglądają podobnie, więc
/// wygrywa układ, w którym ilość razy cena daje kwotę stojącą dalej.
DocLine? _invoiceLine(String row, List<String> pending) {
  DocLine? first;
  for (final (pattern, qty, unit) in [(_unitQty, 3, 2), (_qtyUnit, 2, 3)]) {
    final match = pattern.firstMatch(row);
    if (match == null) continue;
    final line = DocLine(
      // liczba porządkowa stoi przed nazwą
      name: _cleanName(
        [
          ...pending,
          match[1]!.replaceFirst(RegExp(r'^\d{1,3}[.)]?\s+'), ''),
        ].join(' '),
      ),
      qty: _milli(match[qty]!),
      unit: unitName(match[unit]!),
      price: _grosze(match[4]!),
    );
    for (final m in RegExp(_money).allMatches(match[5]!)) {
      if ((_grosze(m[1]!) - line.computed).abs() <= 1) {
        line.total = _grosze(m[1]!);
        return line;
      }
    }
    first ??= line;
  }
  return first;
}

/// Symbole producenta i kody z nazwy, np. `HN-B16/1`, `WHE-1`, `194821`.
List<String> symbolsIn(String name) => [
  for (final word in name.split(RegExp(r'\s+')))
    if (RegExp(r'^[A-Z]{1,5}-[A-Z]{0,3}\d[A-Za-z0-9/.-]*$').hasMatch(word) ||
        RegExp(r'^\d{6,14}$').hasMatch(word))
      word,
];
