import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart' hide matches;
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/quotes/pdf/quote_pdf.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

QuoteLine line(ItemKind k, int price, [int qty = 1000]) => QuoteLine(
  kind: k,
  name: 'Gniazdo łączone',
  unit: 'szt.',
  price: price,
  qty: qty,
);

void main() {
  test('kwoty i ilości', () {
    expect(formatMoney(123456), '1 234,56 zł');
    expect(formatMoney(-5), '−0,05 zł');
    expect(parseMoney('1 234,5'), 123450);
    expect(parseMoney('-3'), isNull);
    expect(parseMoney('abc'), isNull);
    expect(parseQty('2,5'), 2500);
    expect(formatQty(2500), '2,5');
    expect(formatQty(10000), '10');
    expect(matches('Gniazdo podtynkowe łączone', 'gniazd lacz'), isTrue);
  });

  test('rabat tylko od robocizny, VAT po rabacie', () {
    final q = Quote(
      vat: 23,
      discountPercent: 10,
      lines: [line(ItemKind.labor, 10000, 2000), line(ItemKind.material, 5000)],
    );
    expect(q.discount, 2000);
    expect(q.net, 23000);
    expect(q.vatValue, 5290);
    expect(q.gross, 28290);
    q.discountAmount = 99999999;
    expect(q.discount, q.labor);
    expect(q.net, q.material);
  });

  test('zapisana wycena nie zmienia się po zmianie cennika', () {
    final db = openDatabase(null);
    final prices = PriceRepo(db), quotes = QuoteRepo(db);
    final item = PriceItem(name: 'Punkt', price: 10000);
    prices.save(item);
    quotes.save(Quote(lines: [QuoteLine.fromItem(item)]));
    prices.changeByPercent(ItemKind.labor, 10);
    expect(prices.all().single.price, 11000);
    expect(quotes.all().single.lines.single.price, 10000);
  });

  test('usunięte pozycje znikają, kolejność zostaje', () {
    final repo = QuoteRepo(openDatabase(null));
    final q = Quote(
      lines: [
        line(ItemKind.labor, 1),
        line(ItemKind.labor, 2),
        line(ItemKind.labor, 3),
      ],
    );
    repo.save(q);
    q.lines.removeAt(1);
    repo.save(q);
    expect(repo.all().single.lines.map((l) => l.price), [1, 3]);
    repo.delete(q.id);
    expect(repo.all(), isEmpty);
  });

  test('dane zostają po ponownym otwarciu bazy', () {
    final dir = Directory.systemTemp.createTempSync('obwod');
    final path = '${dir.path}/a.db';
    final first = openDatabase(path);
    ClientRepo(first).save(Client(name: 'Żaneta'));
    first.close();
    final second = openDatabase(path);
    expect(ClientRepo(second).all().single.name, 'Żaneta');
    second.close();
    dir.deleteSync(recursive: true);
  });

  test('import cennika', () {
    final r = parseImport(
      'Punkt;szt.;100,50\n\nKabel;m;4;materiał\nzłe;x',
      ItemKind.labor,
    );
    expect(r.items.map((i) => i.price), [10050, 400]);
    expect(r.items.last.kind, ItemKind.material);
    expect(r.badLines, [4]);
  });

  test('PDF z polskimi znakami, wiele stron', () async {
    ByteData font(String n) =>
        ByteData.sublistView(File('assets/fonts/$n').readAsBytesSync());
    final bytes = await buildQuotePdf(
      quote: Quote(
        title: 'Łazienka',
        lines: [for (var i = 0; i < 80; i++) line(ItemKind.labor, 100)],
      ),
      client: Client(name: 'Żółć'),
      setting: (_) => 'ąęść',
      regular: font('DejaVuSans.ttf'),
      bold: font('DejaVuSans-Bold.ttf'),
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
