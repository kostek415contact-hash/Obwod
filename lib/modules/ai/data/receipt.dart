import 'package:obwod/modules/ai/data/ollama.dart';
import 'package:obwod/modules/purchases/data/receipt_parser.dart';

const _number = {'type': 'number'};

const _schema = {
  'type': 'object',
  'properties': {
    'lines': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
          'qty': _number,
          'unit': {'type': 'string'},
          'price': _number,
          'total': _number,
        },
        'required': ['name', 'qty', 'unit', 'price', 'total'],
      },
    },
    'total': _number,
  },
  'required': ['lines', 'total'],
};

/// Kwoty w groszach, ilości w tysięcznych, jak w zwykłym odczycie.
Receipt readReceipt(Map<String, dynamic> answer) {
  int? money(Object? v) =>
      v is num && v.isFinite && v > 0 && v < 1000000 ? (v * 100).round() : null;
  final lines = <DocLine>[];
  for (final l in (answer['lines'] as List? ?? []).whereType<Map>()) {
    final name = l['name'] is String ? (l['name'] as String).trim() : '';
    final qty = l['qty'];
    final total = money(l['total']);
    var price = money(l['price']);
    if (name.isEmpty || qty is! num || !qty.isFinite || qty <= 0) continue;
    if (price == null && total != null) price = (total / qty).round();
    if (price == null) continue;
    final unit = l['unit'] is String ? (l['unit'] as String).trim() : '';
    lines.add(
      DocLine(
        name: name,
        qty: (qty * 1000).round(),
        unit: unit.isEmpty || unit.toLowerCase().startsWith('szt')
            ? 'szt.'
            : unit.toLowerCase(),
        price: price,
        total: total,
      ),
    );
  }
  return Receipt(lines, money(answer['total']));
}

Future<Receipt> receiptFromPhoto(
  Ollama ai,
  List<int> image,
) async => readReceipt(
  parseAnswer(
    await ai.ask(
      'Czytasz polskie paragony i faktury. Zwracasz wyłącznie JSON.',
      'Wypisz wszystkie pozycje od góry do dołu: name dokładnie jak na '
          'dokumencie, qty ilość, unit jednostka, price cena za jednostkę, '
          'total wartość pozycji, a osobno total cała suma. Nie zmyślaj; czego '
          'nie widać, daj 0.',
      image: image,
      schema: _schema,
    ),
  ),
);
