import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/ui/progress_dialog.dart';
import 'package:obwod/core/util/files.dart';
import 'package:obwod/modules/boards/data/boards.dart';
import 'package:obwod/modules/protocols/data/gaps.dart';
import 'package:obwod/modules/protocols/data/mpi520.dart';
import 'package:obwod/modules/protocols/data/mpi520_port.dart';
import 'package:obwod/modules/protocols/data/pe6.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/sonel.dart';
import 'package:obwod/modules/protocols/ui/usb_warning.dart';

/// Dodaje obwody z opisanej rozdzielnicy klienta.
Future<void> importFromBoard(
  BuildContext context,
  AppData app,
  Protocol p,
  void Function(VoidCallback) change,
) async {
  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  final id = p.clientId;
  if (id == null) return say('Najpierw wybierz klienta.');
  final boards = app.boards.ofClient(id);
  if (boards.isEmpty) return say('Ten klient nie ma jeszcze rozdzielnicy.');
  final board = boards.length == 1
      ? boards.single
      : await showSheet<Board>(
          context,
          (c) => SheetFrame(
            title: 'Rozdzielnica',
            actions: [
              OutlinedButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Anuluj'),
              ),
            ],
            child: Column(
              children: [
                for (final b in boards)
                  Card(
                    child: ListTile(
                      title: Text(b.name),
                      onTap: () => Navigator.pop(c, b),
                    ),
                  ),
              ],
            ),
          ),
        );
  if (board == null || !context.mounted) return;
  final added = board.circuits({for (final c in p.circuits) c.id});
  change(() => p.circuits.addAll(added));
  say(
    added.isEmpty
        ? 'Te obwody już są w protokole.'
        : 'Dodano obwodów: ${added.length}',
  );
}

/// Dodaje pomiary z pliku miernika Sonel MPI-520.
Future<void> importFromMeter(
  BuildContext context,
  AppData app,
  Protocol p,
  void Function(VoidCallback) change,
) async {
  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  final picked = await openFile();
  if (picked == null) return;
  final SonelImport data;
  final temp = await Directory.systemTemp.createTemp('obwod-mpi');
  try {
    if (await picked.length() > 20 * 1024 * 1024) {
      throw const FormatException('Plik jest za duży.');
    }
    // Android daje tylko treść pliku, więc czytamy z własnej kopii
    final copy = File('${temp.path}/pomiary.val6');
    await copy.writeAsBytes(await picked.readAsBytes());
    data = readSonel(copy.path);
  } on FormatException catch (e) {
    if (context.mounted) say(e.message);
    return;
  } finally {
    await temp.delete(recursive: true);
  }
  if (!context.mounted) return;
  await addMeterPoints(context, p, change, data);
}

/// Czyta pamięć miernika podłączonego kablem USB (Linux).
Future<void> importFromUsb(
  BuildContext context,
  Protocol p,
  void Function(VoidCallback) change,
) async {
  void say(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), duration: const Duration(seconds: 10)),
  );
  final port = findMpi520();
  if (port == null) {
    return say(
      'Nie widzę miernika. Ustaw przełącznik na MEM i podłącz kabel USB.',
    );
  }
  String? error;
  final data = await withProgress(context, 'Czytam miernik…', (report) async {
    SerialLink? link;
    try {
      link = await SerialLink.open(port);
      return await readMpi520(link, progress: report);
    } on FormatException catch (e) {
      error = e.message;
    } on FileSystemException {
      error = 'Połączenie z miernikiem zostało przerwane.';
    } finally {
      await link?.close();
    }
    return null;
  });
  if (!context.mounted) return;
  if (error != null) return say(error!);
  if (data == null) return;
  final before = p.circuits.length;
  await addMeterPoints(context, p, change, data);
  if (p.circuits.length == before || !context.mounted) return;
  change(() => p.forms[usbCheckKey] = '1');
  await showUsbWarning(context);
}

/// Zapisuje surową pamięć miernika do pliku, który można wysłać do analizy.
Future<void> saveMeterDump(BuildContext context) async {
  void say(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), duration: const Duration(seconds: 10)),
  );
  final port = findMpi520();
  if (port == null) {
    return say(
      'Nie widzę miernika. Ustaw przełącznik na MEM i podłącz kabel USB.',
    );
  }
  String? error;
  final dump = await withProgress(context, 'Czytam pamięć…', (report) async {
    SerialLink? link;
    try {
      link = await SerialLink.open(port);
      return await dumpMpi520(link, progress: report);
    } on FormatException catch (e) {
      error = e.message;
    } on FileSystemException {
      error = 'Połączenie z miernikiem zostało przerwane.';
    } finally {
      await link?.close();
    }
    return null;
  });
  if (!context.mounted) return;
  if (error != null) return say(error!);
  if (dump != null) {
    await deliverFile(
      context,
      'mpi520-surowe.json',
      utf8.encode(dump),
      'application/json',
    );
  }
}

/// Pyta o zabezpieczenie i dopisuje do protokołu tylko nowe punkty.
Future<void> addMeterPoints(
  BuildContext context,
  Protocol p,
  void Function(VoidCallback) change,
  SonelImport data,
) async {
  void say(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), duration: const Duration(seconds: 8)),
  );
  final notes = data.notes.map((n) => ' $n').join();
  final known = {for (final c in p.circuits) c.id};
  final added = data.circuits.where((c) => !known.contains(c.id)).toList();
  if (added.isEmpty) return say('Nie ma nowych pomiarów do dodania.$notes');
  // miernik nie wie, jakie jest zabezpieczenie, a od niego zależy ocena Zs
  final fuse = await showSheet<(String, double?)>(
    context,
    (c) => SheetFrame(
      title: 'Zabezpieczenie dla ${added.length} pomiarów',
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Anuluj'),
        ),
      ],
      child: Column(
        children: [
          for (final (type, amps) in [
            ('B', 10),
            ('B', 16),
            ('B', 20),
            ('B', 25),
            ('C', 16),
            ('C', 20),
          ])
            Card(
              child: ListTile(
                title: Text('$type$amps'),
                onTap: () => Navigator.pop(c, (type, amps.toDouble())),
              ),
            ),
          Card(
            child: ListTile(
              title: const Text('Uzupełnię przy każdym obwodzie'),
              onTap: () => Navigator.pop(c, ('B', null)),
            ),
          ),
        ],
      ),
    ),
  );
  if (fuse == null || !context.mounted) return;
  for (final c in added) {
    c
      ..type = fuse.$1
      ..amps = fuse.$2;
  }
  change(() {
    final at = data.measuredAt;
    if (p.circuits.isEmpty && at != null) {
      p.createdAt = at.millisecondsSinceEpoch;
    }
    if (p.meter.isEmpty) p.meter = 'Sonel MPI-520';
    if (p.text('meterSerial').isEmpty && data.serial.isNotEmpty) {
      p.extra['meterSerial'] = data.serial;
    }
    p.circuits.addAll(added);
  });
  say(
    'Dodano obwodów: ${added.length}.'
    '${data.earth.isEmpty ? '' : ' Uziemienie (${data.earth.join(', ')}) wpisz w uwagach.'}'
    '$notes',
  );
}

/// Dodaje punkty z protokołu Sonel PE6.
Future<void> importFromPe6(
  BuildContext context,
  AppData app,
  Protocol p,
  void Function(VoidCallback) change,
) async {
  void say(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), duration: const Duration(seconds: 8)),
  );
  final picked = await openFile();
  if (picked == null) return;
  final Pe6Import data;
  final temp = await Directory.systemTemp.createTemp('obwod-pe6');
  try {
    if (await picked.length() > 200 * 1024 * 1024) {
      throw const FormatException('Plik jest za duży.');
    }
    final copy = File('${temp.path}/protokol.pe6');
    await copy.writeAsBytes(await picked.readAsBytes());
    data = readPe6(copy.path);
  } on FormatException catch (e) {
    if (context.mounted) say(e.message);
    return;
  } finally {
    await temp.delete(recursive: true);
  }
  if (!context.mounted) return;
  final known = {for (final c in p.circuits) c.id};
  final added = data.circuits.where((c) => !known.contains(c.id)).toList();
  final left = data.skipped.values.fold(0, (a, b) => a + b);
  final rest = left == 0
      ? ''
      : ' Nie wczytano $left wierszy z innych badań '
            '(${data.skipped.keys.join(', ')}).';
  if (added.isEmpty) return say('Nie ma nowych punktów do dodania.$rest');
  change(() => p.circuits.addAll(added));
  say('Dodano punktów: ${added.length}. Sprawdź je przed wydrukiem.$rest');
}
