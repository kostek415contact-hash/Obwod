import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Wiersz do przepisania na fakturę. Rabat osobno, jak w polach faktury:
/// cena, rabat i wartość netto po rabacie.
typedef InvoiceRow = ({
  String name,
  String unit,
  int qty,
  int price,
  int discount,
  int net,
});

/// Pozycje wyceny z rabatem rozłożonym na te, których dotyczy. Suma
/// wartości zgadza się z netto wyceny co do grosza.
List<InvoiceRow> invoiceRows(Quote q) {
  final base = q.discountBase, all = q.discount;
  var seen = 0, given = 0;
  return [
    for (final l in q.lines)
      () {
        var cut = 0;
        // rabat obejmuje robociznę i koszty „z rabatem”
        final discounted =
            l.isDiscountedCost || (!l.isCost && l.kind == ItemKind.labor);
        if (discounted && base > 0) {
          // od sumy narastająco, więc grosze z zaokrągleń nie giną
          seen += l.value;
          final upTo = (all * seen / base).round();
          cut = upTo - given;
          given = upTo;
        }
        return (
          name: l.name,
          unit: l.isCost ? 'usł.' : l.unit,
          qty: l.qty,
          price: l.price,
          discount: cut,
          net: l.value - cut,
        );
      }(),
  ];
}

/// Kwota do wklejenia w polu liczbowym: bez spacji i „zł”.
String plainMoney(int gr) =>
    '${gr < 0 ? '-' : ''}${gr.abs() ~/ 100},${(gr.abs() % 100).toString().padLeft(2, '0')}';

/// Całość jako tekst, np. do notatki albo dla księgowej.
String invoiceText({required Quote quote, required List<String> buyer}) => [
  'Nabywca:',
  ...buyer,
  '',
  'Pozycje (netto):',
  for (final (i, r) in invoiceRows(quote).indexed)
    '${i + 1}. ${r.name}; ${formatQty(r.qty)} ${r.unit} × ${plainMoney(r.price)}'
        '${r.discount > 0 ? '; rabat ${plainMoney(r.discount)}' : ''}'
        '; wartość ${plainMoney(r.net)}',
  '',
  'Netto ${plainMoney(quote.net)}',
  'VAT ${quote.vatLabel} ${plainMoney(quote.vatValue)}',
  'Brutto ${plainMoney(quote.gross)}',
].join('\n');
