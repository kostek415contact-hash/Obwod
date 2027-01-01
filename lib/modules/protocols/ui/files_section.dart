import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/protocols/ui/entry_sheet.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/sets.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/data/notify.dart';

const _images = XTypeGroup(
  label: 'Zdjęcia',
  extensions: ['jpg', 'jpeg', 'png'],
  mimeTypes: ['image/jpeg', 'image/png'],
);

/// Osoby na protokole, przyrząd, normy, logo i załączniki.
class ProtocolDataScreen extends StatefulWidget {
  const ProtocolDataScreen(this.app, {super.key});
  final AppData app;
  @override
  State<ProtocolDataScreen> createState() => _ProtocolDataScreenState();
}

class _ProtocolDataScreenState extends State<ProtocolDataScreen> {
  late final files = ProtocolFiles(widget.app.directory, widget.app.settings);

  @override
  void initState() {
    super.initState();
    seedProtocolData(widget.app);
  }

  Future<void> run(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(e is FormatException ? e.message : 'Nie udało się: $e'),
        ),
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> pick(Future<void> Function(List<int>) save) => run(() async {
    final picked = await openFile(acceptedTypeGroups: [_images]);
    if (picked != null) await save(await picked.readAsBytes());
  });

  Widget card(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );

  /// Przycisk na szerokość napisu, nie całej karty.
  Widget left(Widget child) =>
      Align(alignment: Alignment.centerLeft, child: child);

  /// Jeden wygląd wiersza dla każdej osoby i każdego miernika.
  Widget entry({
    required String title,
    required List<String> details,
    required bool scanned,
    required bool main,
    required VoidCallback edit,
    required VoidCallback makeMain,
    required VoidCallback delete,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(
      [...details, scanned ? 'skan dołączony' : 'bez skanu'].join(', '),
    ),
    onTap: edit,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(main ? Icons.star : Icons.star_border),
          tooltip: main
              ? 'Wpisywane do nowych protokołów'
              : 'Ustaw jako domyślne',
          onPressed: main ? () {} : makeMain,
        ),
        IconButton(
          icon: const Icon(Icons.edit_outlined),
          tooltip: 'Edytuj',
          onPressed: edit,
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'Usuń',
          onPressed: delete,
        ),
      ],
    ),
  );

  String value(String key) => widget.app.settings.get('proto.$key');
  void store(String key, String value) =>
      widget.app.settings.set('proto.$key', value);

  Future<void> writeScan(String letter, String id, Entry e) async {
    if (e.scan case final bytes?) {
      await files.setScan(letter, bytes, id);
    } else if (e.removeScan) {
      final file = files.scan(letter, id);
      if (file.existsSync()) await file.delete();
    }
  }

  // Domyślna osoba siedzi w ustawieniach, pozostałe w synchronizowanej tabeli.

  Person? mainPerson(String role) => value(role).isEmpty
      ? null
      : (
          name: value(role),
          cert: value('${role}Cert'),
          valid: value('${role}Valid'),
        );

  void setMain(String role, Person? person) {
    store('${role}Gone', person == null ? '1' : '');
    store(role, person?.name ?? '');
    store('${role}Cert', person?.cert ?? '');
    store('${role}Valid', person?.valid ?? '');
  }

  List<Person> spare(String role) => [
    for (final o in otherPeople(widget.app, role))
      if (o.name != value(role)) o,
  ];

  /// [old] to edytowana osoba albo null przy dodawaniu.
  Future<void> editPerson(String role, Person? old) async {
    final letter = roleLetters[role]!;
    final main = old == null
        ? mainPerson(role) == null
        : old.name == value(role);
    final oldId = main || old == null ? '' : personScan(role, old.name);
    final taken = {
      for (final o in people(widget.app, role))
        if (o.name != old?.name) o.name,
    };
    final e = await editEntry(
      context,
      title: role == 'inspector'
          ? (old == null ? 'Nowy pomiarowiec' : 'Pomiarowiec')
          : (old == null ? 'Nowy sprawdzający' : 'Sprawdzający'),
      labels: [
        'Imię i nazwisko ($letter)',
        'Numer świadectwa $letter',
        'Ważne do',
      ],
      values: [old?.name ?? '', old?.cert ?? '', old?.valid ?? ''],
      validMonths: 60,
      scanName: 'świadectwo',
      hasScan: old != null && files.scan(letter, oldId).existsSync(),
      validate: (v) => v[0].isEmpty
          ? 'Wpisz imię i nazwisko.'
          : taken.contains(v[0])
          ? 'Ta osoba jest już na liście.'
          : null,
    );
    if (e == null || !mounted) return;
    final person = (name: e.values[0], cert: e.values[1], valid: e.values[2]);
    final id = main ? '' : personScan(role, person.name);
    await run(() async {
      if (main) {
        setMain(role, person);
      } else {
        if (old != null && old.name != person.name) {
          removePerson(widget.app, role, old.name);
          await files.moveScan(letter, oldId, id);
        }
        savePerson(widget.app, role, person);
      }
      await writeScan(letter, id, e);
    });
  }

  Future<void> promotePerson(String role, Person next) => run(() async {
    final letter = roleLetters[role]!;
    final previous = mainPerson(role);
    final id = personScan(role, next.name);
    removePerson(widget.app, role, next.name);
    setMain(role, next);
    if (previous == null) {
      await files.moveScan(letter, id, '');
    } else {
      savePerson(widget.app, role, previous);
      await files.swapScans(letter, '', id);
      await files.moveScan(letter, id, personScan(role, previous.name));
    }
  });

  Future<void> deletePerson(String role, Person person) async {
    if (!await confirm(context, 'Usunąć: ${person.name}?') || !mounted) return;
    final letter = roleLetters[role]!;
    final main = person.name == value(role);
    final next = main ? spare(role).firstOrNull : null;
    await run(() async {
      final id = main ? '' : personScan(role, person.name);
      final file = files.scan(letter, id);
      if (file.existsSync()) await file.delete();
      if (!main) {
        removePerson(widget.app, role, person.name);
      } else {
        // domyślną zostaje następna osoba z listy
        if (next != null) {
          removePerson(widget.app, role, next.name);
          await files.moveScan(letter, personScan(role, next.name), '');
        }
        setMain(role, next);
      }
    });
  }

  Widget personEntry(String role, Person person) {
    final main = person.name == value(role);
    final letter = roleLetters[role]!;
    return entry(
      title: person.name,
      details: [
        if (person.cert.isNotEmpty) 'świadectwo ${person.cert}',
        if (person.valid.isNotEmpty) 'ważne do ${person.valid}',
      ],
      scanned: files
          .scan(letter, main ? '' : personScan(role, person.name))
          .existsSync(),
      main: main,
      edit: () => editPerson(role, person),
      makeMain: () => promotePerson(role, person),
      delete: () => deletePerson(role, person),
    );
  }

  /// [role] to `inspector` (E) albo `supervisor` (D).
  Widget person(String title, String role) => card(title, [
    for (final other in [?mainPerson(role), ...spare(role)])
      personEntry(role, other),
    left(
      FilledButton.tonalIcon(
        onPressed: () => editPerson(role, null),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Dodaj osobę'),
      ),
    ),
  ]);

  Meter? mainMeter() => value('meter').isEmpty && value('meterSerial').isEmpty
      ? null
      : (
          name: value('meter'),
          serial: value('meterSerial'),
          calibration: value('meterCalibration'),
        );

  void setMainMeter(Meter? m) {
    store('meter', m?.name ?? '');
    store('meterSerial', m?.serial ?? '');
    store('meterCalibration', m?.calibration ?? '');
  }

  List<Meter> spareMeters() => [
    for (final m in meters(widget.app))
      if (m.serial != value('meterSerial')) m,
  ];

  bool isMainMeter(Meter m) =>
      m.serial == value('meterSerial') && m.name == value('meter');

  Future<void> editMeter(Meter? old) async {
    final main = old == null ? mainMeter() == null : isMainMeter(old);
    final oldId = main || old == null ? '' : meterScanId(old.serial);
    final taken = {
      for (final m in meters(widget.app))
        if (m.serial != old?.serial) m.serial,
    };
    final e = await editEntry(
      context,
      title: old == null ? 'Nowy miernik' : 'Miernik',
      labels: ['Producent i model', 'Numer seryjny', 'Wzorcowanie do'],
      values: [old?.name ?? '', old?.serial ?? '', old?.calibration ?? ''],
      validMonths: 12,
      scanName: 'świadectwo wzorcowania',
      hasScan: old != null && files.scan('W', oldId).existsSync(),
      // dodatkowe mierniki rozróżnia numer seryjny
      validate: (v) => v[0].isEmpty
          ? 'Wpisz producenta i model.'
          : !main && v[1].isEmpty
          ? 'Wpisz numer seryjny.'
          : v[1].isNotEmpty && taken.contains(v[1])
          ? 'Miernik o tym numerze jest już na liście.'
          : null,
    );
    if (e == null || !mounted) return;
    final m = (
      name: e.values[0],
      serial: e.values[1],
      calibration: e.values[2],
    );
    final id = main ? '' : meterScanId(m.serial);
    await run(() async {
      if (main) {
        setMainMeter(m);
      } else {
        if (old != null && old.serial != m.serial) {
          removeMeter(widget.app, old.serial);
          await files.moveScan('W', oldId, id);
        }
        saveMeter(widget.app, m);
      }
      await writeScan('W', id, e);
    });
  }

  Future<void> promoteMeter(Meter next) => run(() async {
    final previous = mainMeter();
    final id = meterScanId(next.serial);
    removeMeter(widget.app, next.serial);
    setMainMeter(next);
    if (previous == null || previous.serial.isEmpty) {
      // miernika bez numeru nie da się trzymać jako dodatkowego
      await files.moveScan('W', id, '');
    } else {
      saveMeter(widget.app, previous);
      await files.swapScans('W', '', id);
      await files.moveScan('W', id, meterScanId(previous.serial));
    }
  });

  Future<void> deleteMeter(Meter m) async {
    if (!await confirm(context, 'Usunąć miernik ${m.name}?') || !mounted)
      return;
    final main = isMainMeter(m);
    final next = main ? spareMeters().firstOrNull : null;
    await run(() async {
      final file = files.scan('W', main ? '' : meterScanId(m.serial));
      if (file.existsSync()) await file.delete();
      if (!main) {
        removeMeter(widget.app, m.serial);
      } else {
        if (next != null) {
          removeMeter(widget.app, next.serial);
          await files.moveScan('W', meterScanId(next.serial), '');
        }
        setMainMeter(next);
      }
    });
  }

  Widget meterEntry(Meter m) {
    final main = isMainMeter(m);
    return entry(
      title: m.name,
      details: [
        if (m.serial.isNotEmpty) 'nr ${m.serial}',
        if (m.calibration.isNotEmpty) 'wzorcowanie do ${m.calibration}',
      ],
      scanned: files.scan('W', main ? '' : meterScanId(m.serial)).existsSync(),
      main: main,
      edit: () => editMeter(m),
      makeMain: () => promoteMeter(m),
      delete: () => deleteMeter(m),
    );
  }

  Widget meter() => card('Przyrządy pomiarowe', [
    for (final m in [?mainMeter(), ...spareMeters()]) meterEntry(m),
    left(
      FilledButton.tonalIcon(
        onPressed: () => editMeter(null),
        icon: const Icon(Icons.add),
        label: const Text('Dodaj miernik'),
      ),
    ),
  ]);

  Widget notifications() => card('Przypomnienia o przeglądach', [
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Powiadomienia w telefonie'),
      subtitle: const Text('14 dni przed terminem i w dniu terminu, o 9:00'),
      value: widget.app.settings.get('notify.due') == '1',
      onChanged: (v) async {
        widget.app.settings.set('notify.due', v ? '1' : '0');
        setState(() {});
        await scheduleReminders(widget.app, ask: v);
      },
    ),
  ]);

  Widget norms() => card('Akty prawne i normy', [
    TextFormField(
      initialValue: widget.app.settings.get('proto.norms'),
      minLines: 4,
      maxLines: 14,
      decoration: const InputDecoration(labelText: 'Po jednej w wierszu'),
      onChanged: (v) => widget.app.settings.set('proto.norms', v.trim()),
    ),
  ]);

  Widget logo() {
    final bytes = files.logoNow();
    return card('Logo', [
      const Text('Na PDF protokołu i wyceny.'),
      const SizedBox(height: 8),
      if (bytes != null)
        SizedBox(
          height: 120,
          child: Image.memory(
            bytes,
            errorBuilder: (_, _, _) => const Center(child: Text('logo')),
          ),
        ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => pick(files.setLogo),
        icon: const Icon(Icons.image_outlined),
        label: Text(bytes != null ? 'Zmień logo' : 'Dodaj logo'),
      ),
      if (bytes != null)
        TextButton(
          onPressed: () async {
            if (await confirm(context, 'Usunąć logo?')) {
              await run(files.removeLogo);
            }
          },
          child: const Text('Usuń logo'),
        ),
    ]);
  }

  Widget attachments() => card('Załączniki', [
    const Text('Zdjęcia i PDF, dołączane na końcu protokołu.'),
    for (final f in files.list())
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(p.basename(f.path)),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'Usuń załącznik',
          onPressed: () async {
            if (await confirm(context, 'Usunąć ${p.basename(f.path)}?')) {
              await run(() => f.delete());
            }
          },
        ),
      ),
    const SizedBox(height: 8),
    OutlinedButton.icon(
      onPressed: () => run(() async {
        for (final f in await openFiles(acceptedTypeGroups: [scanFiles])) {
          await files.add(f.name, await f.readAsBytes());
        }
      }),
      icon: const Icon(Icons.add),
      label: const Text('Dodaj załącznik'),
    ),
  ]);

  @override
  Widget build(BuildContext context) {
    final who = [
      person('Wykonujący pomiary (E)', 'inspector'),
      person('Sprawdzający (D)', 'supervisor'),
    ];
    final tools = [meter(), norms()];
    final paper = [
      logo(),
      attachments(),
      if (Platform.isAndroid) notifications(),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          'Te dane wpisują się do nowych protokołów. Kolejne osoby, mierniki '
          'i zestawy punktów synchronizują się między urządzeniami. Główne '
          'dane i pliki zostają na tym urządzeniu.',
          style: TextStyle(color: Palette.of(context).muted),
        ),
      ),
    ];
    // tyle kolumn, ile się zmieści bez rozciągania pól
    Widget columns(List<List<Widget>> all) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, cards) in all.indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: Column(children: cards)),
        ],
      ],
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Dane do protokołów')),
      body: LayoutBuilder(
        builder: (context, size) => SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: size.maxWidth < 760
              ? Narrow(
                  width: 560,
                  child: Column(children: [...who, ...tools, ...paper]),
                )
              : Narrow(
                  width: 1760,
                  child: size.maxWidth < 1200
                      ? columns([
                          [...who, ...paper],
                          tools,
                        ])
                      : columns([who, tools, paper]),
                ),
        ),
      ),
    );
  }
}
