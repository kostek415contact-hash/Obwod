import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/ui/progress_dialog.dart';
import 'package:obwod/core/util/files.dart';
import 'package:obwod/modules/boards/data/boards.dart';
import 'package:obwod/modules/protocols/data/earth.dart';
import 'package:obwod/modules/protocols/data/gaps.dart';
import 'package:obwod/modules/protocols/data/merge.dart';
import 'package:obwod/modules/protocols/data/mpi520.dart';
import 'package:obwod/modules/protocols/data/mpi520_port.dart';
import 'package:obwod/modules/protocols/data/pe6.dart';
import 'package:obwod/modules/protocols/data/pe6_apply.dart';
import 'package:obwod/modules/protocols/ui/pe6_items_sheet.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/rows.dart';
import 'package:obwod/modules/protocols/data/sonel.dart';
import 'package:obwod/modules/protocols/ui/fuse_entry.dart';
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

/// Dopisuje pomiary uziemienia z miernika do tabeli uziemień; oddaje liczbę
/// nowych. Wymaganej wartości miernik nie zna.
int addEarth(Protocol p, SonelImport data) {
  var added = 0;
  for (final e in data.earth) {
    final row = EarthRow(p, e.id);
    if (row.get('r').isNotEmpty) continue;
    row.set('n', nextOrder(p, 'earth'));
    row.set('name', e.name);
    row.set('r', e.value);
    p.forms['earth'] = '1';
    added++;
  }
  return added;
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
  final known = _known(p);
  final added = data.circuits.where((c) => !known.contains(c.id)).toList();
  if (added.isEmpty) {
    var earth = 0;
    change(() => earth = addEarth(p, data));
    return say(
      earth == 0
          ? 'Nie ma nowych pomiarów do dodania.$notes'
          : 'Dodano uziemienia: $earth.$notes',
    );
  }
  // miernik nie wie, jakie jest zabezpieczenie, a od niego zależy ocena Zs
  final protected = added.where((c) => !rcdOnly(c)).toList();
  final fuse = protected.isEmpty
      ? ('B', null)
      : await pickFuse(context, protected.length);
  if (fuse == null || !context.mounted) return;
  for (final c in protected) {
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
    addEarth(p, data);
  });
  say(
    'Dodano obwodów: ${added.length}.'
    '${data.earth.isEmpty ? '' : ' Uziemienia: ${data.earth.length}, w „Innych pomiarach”; uzupełnij wymaganą wartość.'}'
    '$notes',
  );
  await _askRcdType(context, added, change);
  if (!context.mounted) return;
  // „przy każdym obwodzie” od razu otwiera wpisywanie po kolei
  if (fuse.$2 == null && context.mounted) {
    // najpierw wyłączniki, potem różnicówki
    await enterFuses(context, p, [
      ...protected,
      ...added.where(rcdOnly),
    ], change);
  }
}

/// Punkty, których import nie dodaje drugi raz: obecne, połączone z innymi
/// oraz RCD siedzące jeszcze w jednym punkcie z pętlą (starszy import).
Set<String> _known(Protocol p) => {
  for (final c in p.circuits) c.id,
  for (final c in p.circuits)
    if (combinedRcd(c)) rcdIdOf(c.id),
  ...mergedIds(p),
};

Future<void> _askRcdType(
  BuildContext context,
  List<Circuit> points,
  void Function(VoidCallback) change,
) async {
  final bare = [
    for (final c in points)
      if (c.hasRcd && c.rcdType.isEmpty) c,
  ];
  if (bare.isEmpty || !context.mounted) return;
  final type = await pickRcdType(context, bare.length);
  if (type == null) return;
  change(() {
    for (final c in bare) {
      c.rcdType = type;
    }
  });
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
  final known = _known(p);
  final added = data.circuits.where((c) => !known.contains(c.id)).toList();
  final left = data.skipped.values.fold(0, (a, b) => a + b);
  final rest = left == 0
      ? ''
      : ' Nie wczytano $left wierszy z innych badań '
            '(${data.skipped.keys.map((k) => pe6TableNames[k] ?? k).join(', ')}).';
  final plain = data.rows.where((r) => r.survey == 'other').length;
  // punkty wczytane starszą wersją: oznacz te bez pętli
  final bare = {
    for (final c in data.circuits)
      if (c.noLoop) c.id,
  };
  final fix = [
    for (final c in p.circuits)
      if (bare.contains(c.id) && !c.noLoop) c,
  ];
  // wpisanych już ocen i uwag nie nadpisujemy
  final forms = {
    for (final e in data.forms.entries)
      if (!p.forms.containsKey(e.key)) e.key: e.value,
  };
  final rows = [
    for (final r in data.rows)
      if (!p.forms.keys.any(
        (k) => k.startsWith('${MeasureRow.prefix(r.survey)}${r.id}.'),
      ))
        r,
  ];
  final items = data.header == null
      ? <Pe6Item>[]
      : pe6Items(app, p, data.header!);
  if (added.isEmpty &&
      forms.isEmpty &&
      fix.isEmpty &&
      rows.isEmpty &&
      items.isEmpty) {
    return say('Nie ma nic nowego do dodania.$rest');
  }
  var chosen = <Pe6Item>[];
  if (items.isNotEmpty) {
    final picked = await pickPe6Items(context, items);
    if (picked == null || !context.mounted) return;
    chosen = picked;
  }
  // zapisy do bazy i plików przed odświeżeniem ekranu
  for (final item in chosen) {
    await item.apply();
  }
  if (!context.mounted) return;
  change(() {
    for (final c in fix) {
      c.noLoop = true;
    }
    p.circuits.addAll(added);
    p.forms.addAll(forms);
    for (final r in rows) {
      final order = nextOrder(p, r.survey);
      p.forms[r.survey] = '1';
      for (final e in {'n': order, ...r.fields}.entries) {
        p.forms['${MeasureRow.prefix(r.survey)}${r.id}.${e.key}'] = e.value;
      }
    }
  });
  final rated = forms.values.where((v) => v == 'C').length;
  say(
    'Dodano punktów: ${added.length}. '
    '${chosen.isEmpty ? '' : 'Dane z pliku: ${chosen.length}. '}'
    '${rated == 0 ? '' : 'Oględziny: $rated pozycji jako zgodne. '}'
    '${data.unrated == 0 ? '' : 'Oceń ręcznie oględziny: ${data.unrated}. '}'
    '${rows.isEmpty ? '' : 'Inne pomiary, wierszy: ${rows.length}. '}'
    '${plain == 0 ? '' : 'W „Pozostałych pomiarach” ($plain) sprawdź jednostki i wpisz ocenę. '}'
    'Sprawdź wszystko przed wydrukiem.$rest',
  );
}

/// Zabezpieczenie dla wielu punktów naraz; bez In, gdy każdy ma inne.
Future<(String, double?)?> pickFuse(BuildContext context, int count) =>
    showSheet<(String, double?)>(
      context,
      (c) => SheetFrame(
        title: 'Zabezpieczenie dla $count pomiarów',
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Anuluj'),
          ),
        ],
        child: Column(
          children: [
            for (final (type, amps) in [
              for (final a in [6, 10, 16, 20, 25, 32]) ('B', a),
              for (final a in [10, 16, 20, 25, 32]) ('C', a),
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

/// Pasek nad pomiarami, gdy punktom z pętlą brakuje zabezpieczenia.
class MissingFuseBar extends StatelessWidget {
  const MissingFuseBar(this.protocol, {super.key, required this.change});

  final Protocol protocol;
  final void Function([VoidCallback?]) change;

  @override
  Widget build(BuildContext context) {
    final bare = [
      for (final c in protocol.circuits)
        if (c.zs != null && c.amps == null && c.ia == null) c,
    ];
    final untyped = [
      for (final c in protocol.circuits)
        if (c.hasRcd && c.rcdType.isEmpty) c,
    ];
    final mixed = [
      for (final c in protocol.circuits)
        if ((c.id.startsWith('mpi-') || c.id.startsWith('pe6-')) &&
            combinedRcd(c))
          c,
    ];
    final unnamed = protocol.circuits
        .where((c) => rcdOnly(c) && c.rcdMaker.isEmpty)
        .toList();
    if (bare.isEmpty && untyped.isEmpty && mixed.isEmpty && unnamed.isEmpty) {
      return const SizedBox.shrink();
    }
    final actions = <(String, VoidCallback)>[
      if (mixed.isNotEmpty)
        (
          'Oddziel RCD od pętli (${mixed.length})',
          () => change(() => splitProtocolRcd(protocol, mixed)),
        ),
      if (bare.isNotEmpty)
        (
          'Zabezpieczenia po kolei (${bare.length})',
          () => enterFuses(context, protocol, bare, change),
        ),
      if (bare.length > 1)
        (
          'Jedno zabezpieczenie dla wszystkich (${bare.length})',
          () async {
            final fuse = await pickFuse(context, bare.length);
            if (fuse == null || fuse.$2 == null) return;
            change(() {
              for (final c in bare) {
                c
                  ..type = fuse.$1
                  ..amps = fuse.$2;
              }
            });
          },
        ),
      if (unnamed.isNotEmpty)
        (
          'Dane RCD (${unnamed.length})',
          () => enterFuses(context, protocol, unnamed, change),
        ),
      if (untyped.isNotEmpty)
        (
          'Typ RCD (${untyped.length})',
          () => _askRcdType(context, untyped, change),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: PopupMenuButton<VoidCallback>(
          tooltip: 'Braki w punktach',
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            for (final (label, action) in actions)
              PopupMenuItem(value: action, child: Text(label)),
          ],
          child: Chip(
            avatar: const Icon(Icons.rule, size: 18),
            label: Text('Do uzupełnienia (${actions.length})'),
          ),
        ),
      ),
    );
  }
}
