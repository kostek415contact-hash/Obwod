import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

void main() {
  test('pamięć odczytów widzi każdą zmianę, także cofniętą', () {
    final app = AppData(openDatabase(null), '.');
    final client = Client(name: 'Adam');
    app.clients.save(client);
    final quote = Quote(clientId: client.id, title: 'A');
    app.quotes.save(quote);
    expect(app.quotes.all().single.title, 'A');
    expect(app.clients.names()[client.id], 'Adam');

    quote.title = 'B';
    quote.lines.add(
      QuoteLine(kind: ItemKind.labor, name: 'x', unit: 'szt.', price: 100),
    );
    app.quotes.save(quote);
    expect(app.quotes.all().single.title, 'B');
    expect(app.quotes.all().single.net, 100);
    // zmiana zwróconego obiektu bez zapisu nie zostaje w pamięci
    app.quotes.all().single.title = 'niezapisane';
    expect(app.quotes.all().single.title, 'B');

    app.db.execute('BEGIN');
    app.clients.delete(client.id);
    expect(app.clients.all(), isEmpty);
    app.db.execute('ROLLBACK');
    expect(app.clients.all().single.name, 'Adam');
  });

  test('baza na dysku dostaje indeksy i otwiera się ponownie', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/obwod.db';
    openDatabase(path).close();
    final db = openDatabase(path);
    addTearDown(db.close);
    expect(db.select('PRAGMA journal_mode').first.values.first, 'wal');
    expect(
      db.select(
        "SELECT 1 FROM sqlite_master WHERE type='index' AND name='quote_lines_quote_id'",
      ),
      hasLength(1),
    );
  });

  test('animacje są domyślnie włączone i dają się wyłączyć', () {
    expect(Look.decode('noc,b').motion, true);
    final off = const Look().copyWith(motion: false);
    expect(Look.decode(off.encode()).motion, false);
  });
}
