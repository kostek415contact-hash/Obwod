import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obwod/modules/updates/data/updater.dart';

// osobny plik: testWidgets podmienia klienta HTTP na atrapę
void main() {
  test('przerwane pobieranie jest wznawiane', () async {
    final file = List.generate(100000, (i) => i % 251);
    final ranges = <String?>[];
    final server = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(server.close);
    server.listen((socket) {
      socket.listen((bytes) async {
        final range = RegExp(
          r'range: bytes=(\d+)-',
          caseSensitive: false,
        ).firstMatch(String.fromCharCodes(bytes))?[1];
        ranges.add(range);
        final from = int.parse(range ?? '0');
        final rest = file.sublist(from);
        final head = range == null
            ? 'HTTP/1.1 200 OK\r\n'
            : 'HTTP/1.1 206 Partial Content\r\n'
                  'Content-Range: bytes $from-${file.length - 1}/${file.length}\r\n';
        socket.write(
          '${head}Content-Length: ${rest.length}\r\nConnection: close\r\n\r\n',
        );
        // pierwsze dwie próby urywają się w połowie
        socket.add(ranges.length < 3 ? rest.sublist(0, 30000) : rest);
        await socket.flush();
        await socket.close();
      });
    });
    final got = await download(
      Uri.parse('http://127.0.0.1:${server.port}/x'),
      null,
      Duration.zero,
    );
    expect(got, file);
    expect(ranges, [null, '30000', '60000']);
  });
}
