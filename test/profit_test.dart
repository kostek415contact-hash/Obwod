import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/modules/payments/data/payments.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/protocols/data/signature.dart';
import 'package:obwod/modules/quotes/data/profit.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/sync/data/documents.dart';

void main() {
  Quote quote() => Quote(
    lines: [
      QuoteLine(
        kind: ItemKind.labor,
        name: 'Punkt',
        unit: 'szt.',
        price: 10000,
      ),
      QuoteLine(
        kind: ItemKind.material,
        name: 'Puszka',
        unit: 'szt.',
        price: 200,
        qty: 10000,
        buyPrice: 100,
      ),
      QuoteLine(kind: ItemKind.material, name: 'Listwa', unit: 'm', price: 500),
    ],
  );

  test('zysk: ceny zakupu, koszty i brakujące ceny', () {
    final r = profitOf(quote(), const [], 1500);
    expect(r.material, 1000);
    expect(r.profit, 12500 - 1000 - 1500);
    expect(r.unknown, ['Listwa']);
  });

  test('koszty nie liczą się do wpłat', () {
    final app = AppData(openDatabase(null), '.');
    app.payments.save(Payment(quoteId: 'a', day: 1, amount: 500));
    app.payments.save(Payment(quoteId: 'a', day: 2, amount: 0, cost: 300));
    expect(app.payments.ofQuote('a').single.amount, 500);
    expect(app.payments.costs('a').single.cost, 300);
  });

  test('podpis traci ważność po zmianie i przechodzi przez synchronizację', () {
    final app = AppData(openDatabase(null), '.');
    final q = quote();
    q.signature = Signature('Jan Testowy', 1, q.fingerprint, [
      [0, 0, 10, 10],
    ]).encode();
    app.quotes.save(q);
    final other = AppData(openDatabase(null), '.');
    writeDoc(other.db, 'quote', q.id, readDocs(app.db, 'quote')[q.id]!);
    final copy = other.quotes.all().single;
    expect(copy.signed?.name, 'Jan Testowy');
    expect(copy.lines[1].buyPrice, 100);
    // pozycja bez ceny zakupu nie może udawać zmiany
    expect(
      (readDocs(other.db, 'quote')[q.id]!.data['lines'] as List).first,
      isNot(contains('buy_price')),
    );
    copy.lines.first.qty = 2000;
    expect(copy.signed, isNull);
  });

  test('dopisany koszt dolicza się klientowi, bez rabatu', () {
    final q = Quote(
      discountPercent: 10,
      lines: [
        QuoteLine(
          kind: ItemKind.labor,
          name: 'Punkt',
          unit: 'szt.',
          price: 10000,
        ),
        QuoteLine.cost('', 12200),
      ],
    );
    expect(q.labor, 10000);
    expect(q.discount, 1000);
    expect(q.extra, 12200);
    expect(q.net, 21200);
    expect(q.costs.single.name, 'Koszt');
    expect(q.linesOf(ItemKind.labor).single.name, 'Punkt');
    // koszt przechodzi przez: nie zwiększa zysku
    expect(profitOf(q, const [], 0).profit, 9000);
    expect(Quote(lines: [QuoteLine.cost('Dojazd', 12200)]).gross, 15006);
  });

  test('koszt z rabatem stoi osobno od robocizny, a rabat go obejmuje', () {
    final q = Quote(
      discountPercent: 10,
      lines: [QuoteLine.cost('Pomocnik', 10000, discounted: true)],
    );
    expect(q.labor, 0);
    expect(q.extra, 10000);
    expect(q.costs.single.isDiscountedCost, isTrue);
    expect(q.discount, 1000);
    expect(q.net, 9000);
  });
}
