import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/data/change_api.dart';
import 'package:obwod/modules/sync/data/crdt/change.dart';
import 'package:obwod/modules/sync/data/crdt/fields.dart';

Change _change(int i, {String field = 'name', String? rid}) => Change(
  cid: 'c$i',
  kind: 'client',
  rid: rid ?? 'r$i',
  field: path([field]),
  value: '"$i"',
  hlc: '$i'.padLeft(10, '0'),
  base: '',
  device: 'd',
  author: 'a@test.pl',
);

/// Paczki, powtórzenia i odmowy bez prawdziwego serwera.
void main() {
  test(
    'paczki po 50, powtórzenie nie dubluje, odmowa nie blokuje reszty',
    () async {
      HttpOverrides.global = null;
      final stored = <Map<String, dynamic>>[];
      final batches = <int>[];
      bool accept(Map<String, dynamic> c) {
        if (c['cid'] == 'c7' || stored.any((s) => s['cid'] == c['cid'])) {
          return false;
        }
        stored.add({...c, 'seq': stored.length + 1});
        return true;
      }

      final server = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final text = await utf8.decoder.bind(request).join();
        final body = text.isEmpty ? null : jsonDecode(text) as Map;
        Object answer = <String, dynamic>{};
        var status = 200;
        if (request.uri.path == '/api/batch') {
          final all = (body!['requests'] as List)
              .map((r) => (r as Map)['body'] as Map<String, dynamic>)
              .toList();
          batches.add(all.length);
          final before = stored.length;
          if (!all.every(accept)) {
            stored.length = before; // paczka w całości albo wcale
            status = 400;
          } else {
            answer = [
              for (var i = 0; i < all.length; i++) {'status': 200},
            ];
          }
        } else if (request.method == 'POST') {
          if (!accept(body!.cast())) status = 400;
        } else {
          final filter = request.uri.queryParameters['filter']!;
          final items = filter.startsWith('cid=')
              ? stored.where((s) => filter == "cid='${s['cid']}'")
              : stored.where(
                  (s) => (s['seq'] as int) > int.parse(filter.split('>').last),
                );
          answer = {'items': items.take(500).toList()};
        }
        request.response
          ..statusCode = status
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(answer));
        await request.response.close();
      });

      final api = ChangeApi(Api('http://127.0.0.1:${server.port}'));
      final changes = [
        for (var i = 0; i < 600; i++) _change(i),
        _change(600, field: 'draft', rid: 'r0'),
      ];
      final refused = await api.push(changes);
      expect(refused.map((c) => c.cid), ['c7']);
      expect(batches.every((n) => n <= 50), isTrue);
      expect(stored, hasLength(600));
      // pole, od którego zależą uprawnienia, poszło pierwsze
      expect(stored.first['cid'], 'c600');
      // rekord przechodzi w całości albo wcale
      final both = [_change(7, rid: 'x'), _change(1000, rid: 'x')];
      expect((await api.push(both)).map((c) => c.cid), ['c7', 'c1000']);
      expect((await api.push(changes)).map((c) => c.cid), ['c7']);
      expect(stored, hasLength(600));
      final got = await api.pull();
      expect([got.changes.length, got.cursor], [600, 600]);
      expect((await api.pull(590)).changes, hasLength(10));
    },
  );
}
