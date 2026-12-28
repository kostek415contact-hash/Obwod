import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:obwod/modules/ai/data/ollama.dart';
import 'package:obwod/modules/ai/data/points.dart';
import 'package:obwod/modules/ai/data/receipt.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

void main() {
  test('adres tylko w sieci lokalnej, z domyślnym portem', () {
    expect(Ollama.normalize('192.168.1.10'), 'http://192.168.1.10:11434');
    expect(Ollama.normalize('127.0.0.1:8000'), 'http://127.0.0.1:8000');
    expect(
      () => Ollama.normalize('https://example.com'),
      throwsFormatException,
    );
  });

  test('z odpowiedzi modelu biorą się tylko znane pola, bez odczytów', () {
    final groups = readGroups({
      'groups': [
        {
          'room': 'Kuchnia',
          'name': 'Gniazdo',
          'count': 3,
          'curve': 'b',
          'amps': 16,
          'rcd': 'RCD1',
          'rcdMa': 30,
          'rcdType': 'A',
          'zs': 0.5,
        },
        {
          'name': 'Płyta',
          'count': 1,
          'curve': 'X',
          'amps': -1,
          'phases': 3,
          'rcd': 'RCD1',
          'rcdMa': 30,
          'rcdType': 'A',
        },
      ],
    });
    final p = Protocol();
    final points = buildPoints(groups, p);
    expect(points.map((c) => c.name), [
      'Gniazdo 1',
      'Gniazdo 2',
      'Gniazdo 3',
      'Płyta',
    ]);
    expect(points.map((c) => c.symbol), ['F1', 'F1', 'F1', 'F2']);
    expect(points.map((c) => c.isoShared), [false, true, true, false]);
    // jeden wyłącznik różnicowy bada się raz
    expect(points.map((c) => c.rcdShared), [false, true, true, true]);
    expect(points.every((c) => c.zs == null && c.riso == null), isTrue);
    expect(points.last.type, 'B');
    expect(points.last.amps, isNull);
  });

  test('pozycje z paragonu w groszach i tysięcznych', () {
    final r = readReceipt({
      'lines': [
        {
          'name': 'Przewód 3x2,5',
          'qty': 12.5,
          'unit': 'MB',
          'price': 4.2,
          'total': 52.5,
        },
        {'name': '', 'qty': 1, 'price': 1},
      ],
      'total': 52.5,
    });
    expect(r.lines.single.qty, 12500);
    expect(r.lines.single.price, 420);
    expect(r.lines.single.consistent, isTrue);
    expect(r.total, 5250);
  });

  test('zapytanie do serwera i błąd o brakującym modelu', () async {
    final server = await HttpServer.bind('127.0.0.1', 0);
    Map<String, dynamic>? sent;
    server.listen((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      sent = body.cast<String, dynamic>();
      if (body['model'] == 'brak') {
        request.response
          ..statusCode = 404
          ..write('{"error":"model not found"}');
      } else {
        request.response.write(
          jsonEncode({
            'message': {'content': 'Wymienić gniazdo.'},
          }),
        );
      }
      await request.response.close();
    });
    final address = 'http://127.0.0.1:${server.port}';
    expect(
      await adviceFor(Ollama(address, 'm'), ['Gniazdo: za duża pętla']),
      'Wymienić gniazdo.',
    );
    expect(sent!['stream'], false);
    await expectLater(
      Ollama(address, 'brak').ask('a', 'b'),
      throwsA(
        isA<AiException>().having((e) => e.message, 'tekst', contains('pull')),
      ),
    );
    await server.close(force: true);
  });
}
