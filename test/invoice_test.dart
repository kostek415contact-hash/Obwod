import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/invoices/data/invoice.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/quotes/pdf/quote_pdf.dart';
import 'package:obwod/modules/sync/data/documents.dart';

Quote quote() => Quote(
  discountPercent: 10,
  lines: [
    QuoteLine(kind: ItemKind.labor, name: 'A', unit: 'szt', price: 3333),
    QuoteLine(kind: ItemKind.material, name: 'B', unit: 'm', price: 500),
    QuoteLine(kind: ItemKind.labor, name: 'C', unit: 'szt', price: 3333),
    QuoteLine.cost('Dojazd', 5000),
    QuoteLine.cost('Pomocnik', 3334, discounted: true),
  ],
);

void main() {
  test('rabat na pozycjach sumuje się do netto wyceny co do grosza', () {
    final q = quote();
    final rows = invoiceRows(q);
    expect(rows.fold(0, (s, r) => s + r.net), q.net);
    expect(rows.fold(0, (s, r) => s + r.discount), q.discount);
    // materiał i zwykły koszt bez rabatu
    expect(rows[1].discount, 0);
    expect(rows[3].discount, 0);
    expect(plainMoney(123456), '1234,56');
    expect(
      invoiceText(quote: q..vat = 0, buyer: ['Przykładowa Firma']),
      contains('VAT zw. 0,00'),
    );
  });

  test('NIP i numer faktury zapisują się i idą w synchronizacji', () {
    final db = openDatabase(null);
    final other = openDatabase(null);
    addTearDown(db.close);
    addTearDown(other.close);
    final client = Client(name: 'Firma', company: true, nip: '1111111111');
    ClientRepo(db).save(client);
    QuoteRepo(db).save(quote()..invoice = 'FV 1/2027');
    for (final kind in ['client', 'quote']) {
      for (final e in readDocs(db, kind).entries) {
        writeDoc(other, kind, e.key, e.value);
      }
    }
    expect(ClientRepo(other).byId(client.id)!.nip, '1111111111');
    expect(QuoteRepo(other).all().single.invoice, 'FV 1/2027');
  });

  test('pro forma powstaje', () async {
    font(String f) =>
        File('assets/fonts/$f').readAsBytesSync().buffer.asByteData();
    final pdf = await buildQuotePdf(
      quote: quote(),
      client: Client(name: 'Firma', company: true, nip: '1111111111'),
      setting: (k) => k == 'bank' ? '00 0000 0000' : '',
      regular: font('DejaVuSans.ttf'),
      bold: font('DejaVuSans-Bold.ttf'),
      proForma: true,
    );
    if (Platform.environment['PDF_OUT'] case final dir?) {
      File('$dir/proforma.pdf').writeAsBytesSync(pdf);
    }
    expect(pdf.length, greaterThan(1000));
  });
}
