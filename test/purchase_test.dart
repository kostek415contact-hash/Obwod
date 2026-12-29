import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/purchases/data/live_reading.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/main.dart';
import 'package:obwod/modules/pricelist/data/codes.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/purchases/data/purchase.dart';
import 'package:obwod/modules/purchases/data/receipt_parser.dart';
import 'package:obwod/modules/purchases/data/rows.dart';
import 'package:obwod/modules/purchases/data/similar.dart';

import 'support/nav.dart';

// zmyślony paragon z układami, które się zdarzają
const receipt = '''
Hurtownia Przykładowa
NIP: 0000000000
PARAGON FISKALNY
PRZEW. YDY 3x2,5 750V MB 100 MB*4.50 450.00A
OPRAWA LED 2x120 IP65
4 SZT*59.04 236.16A
LAMPA LED 30W CZARNA 1 SZT*52.70
52.70A
TS-18 ZŁĄCZKA.. 40 szt*0.85 34.00A
BEDNARKA 30X4 6 KG*10.20 61.20A
AB-B16/1 WYŁ.INSTALACYJNY 194821
2 SZT*12.75 25.50A
Sprzedaż opodatkowana A: 859.56
Kwota PTU A 23% 160.73
SUMA PTU 160.73
SUMA: PLN 859.56
''';

void main() {
  test('paragon: pozycje w jednym i dwóch wierszach, suma', () {
    final r = parseReceipt(receipt.split('\n'));
    expect(r.lines.map((l) => l.qty), [100000, 4000, 1000, 40000, 6000, 2000]);
    expect(r.lines.first.name, 'PRZEW. YDY 3x2,5 750V');
    expect(r.lines.first.unit, 'm');
    expect(r.lines.first.price, 450);
    expect(r.lines[1].name, 'OPRAWA LED 2x120 IP65');
    expect(r.lines[4].name, 'BEDNARKA 30X4');
    expect(r.lines[4].unit, 'kg');
    expect(r.lines.every((l) => l.consistent && l.total != null), isTrue);
    expect(r.total, 85956);
    expect(r.sum, 85956);
    expect(symbolsIn(r.lines.last.name), ['AB-B16/1', '194821']);
    expect(symbolsIn('YDY 5x4/750V'), isEmpty);
  });

  test('paragon: pomyłki skanera nie sklejają pozycji', () {
    final r = parseReceipt([
      'PARAGON FISKALNY',
      'SKRZYNKA TEST 1 SZT=10.00 10.00A',
      'OPASKA 5 SZT*0.90',
      '4.504',
      'WYŁ. RÖŻNICOWY 40A/O.03 1 \$ZT*20.00 20.004',
      'PRZEWÓD PRÓBNY MB 10 MB=2.00',
      '20.00A',
      '0PRAWA TESTOWA 1 5ZT*7.00 7.00A',
      'SUMA: PLN 61.50',
    ]);
    expect(r.lines.map((l) => l.name), [
      'SKRZYNKA TEST',
      'OPASKA',
      'WYŁ. RÓŻNICOWY 40A/0.03',
      'PRZEWÓD PRÓBNY',
      'OPRAWA TESTOWA',
    ]);
    expect(r.lines.every((l) => l.consistent && l.total != null), isTrue);
    expect(r.sum, r.total);
  });

  test('faktura: jednostka przed albo po ilości, netto z wiersza', () {
    final r = parseReceipt([
      '1 Puszka fi60 głęboka szt. 10 0,85 8,50 23% 10,46',
      '2. Przewód YDY 3x1,5 100 m 2,90 290,00 23% 356,70',
      'Razem do zapłaty: 367,16 zł',
    ]);
    expect(r.lines.map((l) => l.name), [
      'Puszka fi60 głęboka',
      'Przewód YDY 3x1,5',
    ]);
    expect(r.lines.map((l) => l.total), [850, 29000]);
    expect(r.total, 36716);
  });

  test('kwoty od tysiąca ze spacją', () {
    final r = parseReceipt([
      'PARAGON FISKALNY',
      'SZAFA 1 SZT*1 234.56 1 234.56A',
      'SUMA: PLN 1 234.56',
    ]);
    expect(r.lines.single.price, 123456);
    expect(r.sum, r.total);
    final f = parseReceipt([
      '1 Przewód YDY 5x10 m 500 12,00 6 000,00 23% 7 380,00',
    ]);
    expect(f.lines.single.total, 600000);
    expect(f.lines.single.qty, 500000);
  });

  test('rabat pod pozycją nie trafia do nazwy następnej', () {
    final r = parseReceipt([
      'PARAGON FISKALNY',
      'PUSZKA 10 SZT*1.00 10.00A',
      'RABAT -2.00 8.00A',
      'LISTWA 1 SZT*5.00 5.00A',
      'SUMA: PLN 13.00',
    ]);
    expect(r.lines.map((l) => l.name), ['PUSZKA', 'LISTWA']);
    expect(r.lines.first.total, 800);
    expect(r.lines.first.unitPrice, 80);
    expect(r.lines.first.consistent, isTrue);
    expect(r.sum, r.total);
  });

  test('suma brutto przy cenach netto, ten sam zakup drugi raz', () {
    expect(isNetSum(1000, 1230, 1), isTrue);
    expect(isNetSum(1000, 1000, 1), isFalse);
    final app = AppData(openDatabase(null), '.');
    List<PurchaseRow> rows() => [
      PurchaseRow(DocLine(name: 'Puszka', qty: 10000, unit: 'szt.', price: 100))
        ..create = true,
    ];
    final first = rows();
    expect(alreadyReceived(app, first, gross: true), isFalse);
    receive(app, first, gross: false);
    final again = rows()..first.item = app.prices.all().single;
    expect(alreadyReceived(app, again, gross: true), isTrue);
    // drugi odczyt dał inną nazwę i nie wskazano materiału
    final misread = rows()..first.line.name = 'Puszko';
    expect(alreadyReceived(app, misread, gross: false), isTrue);
    again.first.line.qty = 20000;
    expect(alreadyReceived(app, again, gross: true), isFalse);
  });

  test('przyjęcie zakupu można usunąć, kwota zdradza powtórkę', () {
    final app = AppData(openDatabase(null), '.');
    List<PurchaseRow> rows(String name) => [
      PurchaseRow(DocLine(name: name, qty: 3000, unit: 'szt.', price: 100))
        ..create = true,
    ];
    receive(app, rows('Puszka'), gross: true, documentTotal: 4567);
    // zupełnie inny odczyt tego samego dokumentu
    final misread = rows('Xyz')..first.line.qty = 1000;
    expect(
      alreadyReceived(app, misread, gross: true, documentTotal: 4567),
      isTrue,
    );
    final added = purchases(app).single;
    removePurchase(app, added);
    expect(purchases(app), isEmpty);
    expect(app.stock.level(app.prices.all().single.id).stock, 0);
    expect(
      alreadyReceived(app, rows('Puszka'), gross: true, documentTotal: 4567),
      isFalse,
    );
  });

  test('skanowanie na żywo łączy klatki i odrzuca pojedyncze pomyłki', () {
    DocLine line(String name, int price) => DocLine(
      name: name,
      qty: 1000,
      unit: 'szt.',
      price: price,
      total: price,
    );
    final live = LiveReading();
    // góra paragonu, z dwiema takimi samymi pozycjami
    Receipt top() => Receipt([
      line('Puszka fi60', 100),
      line('Puszka fi60', 100),
      line('Gniazdo podwójne', 1500),
    ], null);
    live.add(top());
    expect(live.lines, isEmpty);
    live.add(top());
    live.add(top());
    expect(live.lines.length, 3);
    expect(live.lines.every((l) => l.sure), isTrue);
    // dół, z nakładką i jedną przekręconą ceną
    Receipt bottom(int price) => Receipt([
      line('Gniazdo podwójne', price),
      line('Przewód YDYp 3x2,5', 4200),
    ], 5900);
    live.add(bottom(1500));
    live.add(bottom(7500));
    live.add(bottom(1500));
    expect(live.receipt.lines.map((l) => l.price), [100, 100, 1500, 4200]);
    expect(live.complete, isTrue);
  });

  test('przekręcony nagłówek i nazwy z kilku odczytów', () {
    final r = parseReceipt([
      'SKLEP',
      'PHRAGON FISKALNY',
      'ZŁĄCZKA 3x2,5',
      '2 szt. * 1,00 = 2,00 A',
    ]);
    expect(r.lines.single.name, 'ZŁĄCZKA 3x2,5');
    final live = LiveReading();
    for (final name in [
      'KONEKTOR ZENSKI PŁASKI',
      'KONEKIUR ZENSKI PŁASKI',
      'KONEKTOR Z CKI PŁASKI',
      'KONEKTOR ZENSKI PtASKI',
    ]) {
      live.add(
        Receipt([
          DocLine(name: name, qty: 1000, unit: 'szt.', price: 200),
        ], null),
      );
    }
    expect(live.lines.single.best.name, 'KONEKTOR ZENSKI PŁASKI');
  });

  test('przekrzywione zdjęcie: kolumny sklejają się w wiersze', () {
    Piece piece(String text, double x, double y) =>
        (text: text, x: x, y: y + x * 0.05, height: 20, angle: 0.05);
    expect(
      joinRows([
        piece('SZYNA', 0, 0),
        piece('LISTWA', 0, 30),
        piece('10.00', 600, 0),
        piece('20.00', 600, 30),
      ]),
      ['SZYNA 10.00', 'LISTWA 20.00'],
    );
  });

  test('kody: wiele na materiał, karton i zapamiętana nazwa', () {
    var field = addCode('', '590111');
    field = addCode(field, '590222', pack: 100);
    field = addCode(field, '590111');
    field = addAlias(field, 'PUSZKA GŁĘB.');
    final item = PriceItem(kind: ItemKind.material, name: 'P', code: field);
    expect(codesOf(field), [
      (code: '590111', pack: 1),
      (code: '590222', pack: 100),
    ]);
    expect(findCode([item], '590222')?.pack, 100);
    expect(findCode([item], '59022'), isNull);
    expect(findAlias([item], 'puszka głęb.'), item);
  });

  test('podobne: inny przekrój wypada niżej', () {
    final items = [
      for (final n in ['Przewód YDY 3x1,5', 'Przewód YDY 3x2,5', 'Puszka'])
        PriceItem(kind: ItemKind.material, name: n),
    ];
    final found = similarItems(items, 'YDY PRZEW. 3x2,5 750V');
    expect(found.first.name, 'Przewód YDY 3x2,5');
    expect(found.map((i) => i.name), isNot(contains('Puszka')));
  });

  test('przyjęcie: nowy i znany materiał, cena netto, kody', () {
    final app = AppData(openDatabase(null), '.');
    app.settings.set('markup', '20');
    final rows = [
      for (final l in parseReceipt(receipt.split('\n')).lines)
        PurchaseRow(l)..create = true,
    ];
    receive(app, rows, gross: true);
    final cable = app.prices.all().firstWhere(
      (i) => i.name.startsWith('PRZEW'),
    );
    expect(cable.buyPrice, 366);
    expect(cable.price, 439);
    expect(app.stock.level(cable.id).stock, 100000);
    final breaker = app.prices.byCode('AB-B16/1')!;
    expect(app.prices.byCode('194821')?.id, breaker.id);
    // następny paragon sam trafia w ten sam materiał
    final again = parseReceipt(['AB-B16/1 WYŁĄCZNIK 3 SZT*12.75 38.25A'])
        .lines
        .first;
    expect(sureMatch(app.prices.all(), again)?.id, breaker.id);
    receive(app, [PurchaseRow(again)..item = breaker], gross: true);
    expect(app.stock.level(breaker.id).stock, 5000);
    expect(app.prices.all().length, 6);
  });

  testWidgets('paragon z wklejonego tekstu, ekran 360', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final app = AppData(openDatabase(null), '.');
    app.prices.save(
      PriceItem(kind: ItemKind.material, name: 'Puszka fi60', unit: 'szt.'),
    );
    await t.pumpWidget(ObwodApp(app));
    await openModule(t, 'Zakupy');
    await t.pumpAndSettle();
    await t.tap(find.text('Magazyn'));
    await t.pumpAndSettle();
    await t.tap(find.text('Paragon / faktura'));
    await t.pumpAndSettle();
    await t.tap(find.text('Wklej tekst'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byType(TextField),
      'PUSZKA FI60 GŁĘBOKA 10 SZT*1.23 12.30A\nSUMA: PLN 12.30',
    );
    await t.tap(find.text('Zapisz'));
    await t.pumpAndSettle();
    expect(find.text('Są podobne pozycje, wybierz'), findsOneWidget);
    expect(find.textContaining('zgadza się'), findsOneWidget);
    await t.tap(find.text('Wybierz'));
    await t.pumpAndSettle();
    await t.tap(find.text('Puszka fi60').first);
    await t.pumpAndSettle();
    expect(find.textContaining('brak na stanie'), findsOneWidget);
    await t.tap(find.text('Przyjmij na magazyn'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tak'));
    await t.pumpAndSettle();
    final item = app.prices.all().single;
    expect(app.stock.level(item.id).stock, 10000);
    expect(item.buyPrice, 100);
  });
}
