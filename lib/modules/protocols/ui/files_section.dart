import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:obwod/core/app.dart';
import 'package:obwod/modules/protocols/data/notify.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/sets.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/modules/protocols/data/reminders.dart';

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
  late final files = ProtocolFiles(widget.app.directory);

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

  /// Dwa pola obok siebie, a na wąskim ekranie jedno pod drugim.
  Widget pair(Widget a, Widget b) => LayoutBuilder(
    builder: (context, size) => size.maxWidth < 420
        ? Column(children: [a, b])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: 10),
              Expanded(child: b),
            ],
          ),
  );

  /// Wiersz dodatkowej osoby albo miernika.
  Widget entry(
    String title,
    String subtitle,
    String remove,
    VoidCallback delete, {
    Widget? extra,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: subtitle.isEmpty ? null : Text(subtitle),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?extra,
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: remove,
          onPressed: delete,
        ),
      ],
    ),
  );

  Widget meter() => card('Przyrządy pomiarowe', [
    setting('proto.meter', 'Producent i model'),
    pair(
      setting('proto.meterSerial', 'Numer seryjny'),
      setting('proto.meterCalibration', 'Wzorcowanie do', date: true),
    ),
    scanRow('W', 'wzorcowania', 'Dodaj świadectwo wzorcowania'),
    const Divider(height: 24),
    for (final m in meters(widget.app))
      if (m.serial != widget.app.settings.get('proto.meterSerial'))
        entry(
          '${m.name} · nr ${m.serial}',
          m.calibration.isEmpty ? '' : 'wzorcowanie do ${m.calibration}',
          'Usuń miernik',
          () async {
            if (await confirm(context, 'Usunąć miernik ${m.name}?')) {
              removeMeter(widget.app, m.serial);
              if (mounted) setState(() {});
            }
          },
        ),
    left(
      FilledButton.tonalIcon(
        onPressed: addMeter,
        icon: const Icon(Icons.add),
        label: const Text('Dodaj miernik'),
      ),
    ),
  ]);

  Future<void> addPerson(String role) async {
    final v = await askFields(
      context,
      role == 'inspector' ? 'Kolejny pomiarowiec' : 'Kolejny sprawdzający',
      {'Imię i nazwisko': '', 'Numer świadectwa': '', 'Ważne do': ''},
      validate: (v) => v[0].isEmpty
          ? 'Wpisz imię i nazwisko.'
          : v[2].isNotEmpty && parseDay(v[2]) == null
          ? 'Data w formacie dd.mm.rrrr.'
          : null,
    );
    if (v == null || !mounted) return;
    savePerson(widget.app, role, (name: v[0], cert: v[1], valid: v[2]));
    setState(() {});
  }

  Widget otherPerson(String role, Person person) {
    final letter = roleLetters[role]!;
    final id = personScan(role, person.name);
    final has = files.scan(letter, id).existsSync();
    return entry(
      person.name,
      [
        if (person.cert.isNotEmpty) 'świadectwo ${person.cert}',
        if (person.valid.isNotEmpty) 'ważne do ${person.valid}',
      ].join(', '),
      'Usuń osobę',
      () async {
        if (await confirm(context, 'Usunąć: ${person.name}?')) {
          removePerson(widget.app, role, person.name);
          await run(() async {
            final scan = files.scan(letter, id);
            if (scan.existsSync()) await scan.delete();
          });
        }
      },
      extra: IconButton(
        icon: Icon(has ? Icons.check : Icons.attach_file),
        tooltip: has ? 'Zmień skan świadectwa' : 'Dodaj skan świadectwa',
        onPressed: () => pick((b) => files.setScan(letter, b, id)),
      ),
    );
  }

  Future<void> addMeter() async {
    final v = await askFields(
      context,
      'Inny miernik',
      {
        'Producent i model': '',
        'Numer seryjny': '',
        'Następne wzorcowanie (dd.mm.rrrr)': '',
      },
      validate: (v) => v[0].trim().isEmpty || v[1].trim().isEmpty
          ? 'Wpisz model i numer seryjny.'
          : v[2].trim().isNotEmpty && parseDay(v[2].trim()) == null
          ? 'Data w formacie dd.mm.rrrr.'
          : null,
    );
    if (v == null || !mounted) return;
    saveMeter(widget.app, (
      name: v[0].trim(),
      serial: v[1].trim(),
      calibration: v[2].trim(),
    ));
    setState(() {});
  }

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

  /// Odświeża pole po wybraniu daty z kalendarza.
  int picked = 0;

  Widget setting(String key, String label, {bool date = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      key: ValueKey('$key#$picked'),
      initialValue: widget.app.settings.get(key),
      textCapitalization: key.endsWith('Cert')
          ? TextCapitalization.characters
          : TextCapitalization.words,
      keyboardType: date ? TextInputType.datetime : null,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: date
            ? IconButton(
                icon: const Icon(Icons.calendar_month),
                tooltip: 'Wybierz datę',
                onPressed: () => pickDate(key),
              )
            : null,
      ),
      onChanged: (v) => widget.app.settings.set(key, v.trim()),
    ),
  );

  Future<void> pickDate(String key) async {
    final now = DateTime.now();
    final first = DateTime(now.year - 10);
    final last = DateTime(now.year + 15, 12, 31);
    final set = parseDay(widget.app.settings.get(key));
    final d = await showDatePicker(
      context: context,
      initialDate: set == null || set.isBefore(first) || set.isAfter(last)
          ? now
          : set,
      firstDate: first,
      lastDate: last,
    );
    if (d == null || !mounted) return;
    String two(int v) => v.toString().padLeft(2, '0');
    widget.app.settings.set(key, '${two(d.day)}.${two(d.month)}.${d.year}');
    setState(() => picked++);
  }

  Widget scanRow(String letter, String of, String add) {
    final scan = files.scan(letter);
    return Row(
      children: [
        Flexible(
          child: OutlinedButton.icon(
            onPressed: () => pick((b) => files.setScan(letter, b)),
            icon: Icon(scan.existsSync() ? Icons.check : Icons.attach_file),
            label: Text(scan.existsSync() ? 'Zmień skan' : add),
          ),
        ),
        if (scan.existsSync())
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Usuń skan $letter',
            onPressed: () async {
              if (await confirm(context, 'Usunąć skan świadectwa $of?')) {
                await run(() => scan.delete());
              }
            },
          ),
      ],
    );
  }

  /// [role] to `inspector` (E) albo `supervisor` (D).
  Widget person(String title, String role, String letter) => card(title, [
    setting('proto.$role', 'Imię i nazwisko ($letter)'),
    pair(
      setting('proto.${role}Cert', 'Numer świadectwa $letter'),
      setting('proto.${role}Valid', 'Ważne do', date: true),
    ),
    scanRow(letter, letter, 'Dodaj skan świadectwa'),
    const Divider(height: 24),
    for (final other in otherPeople(widget.app, role)) otherPerson(role, other),
    left(
      FilledButton.tonalIcon(
        onPressed: () => addPerson(role),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Dodaj osobę'),
      ),
    ),
  ]);

  Widget logo() => card('Logo', [
    const Text('Na PDF protokołu i wyceny.'),
    const SizedBox(height: 8),
    if (files.logo.existsSync())
      SizedBox(
        height: 120,
        child: Image.memory(
          files.logo.readAsBytesSync(),
          errorBuilder: (_, _, _) => const Center(child: Text('logo')),
        ),
      ),
    const SizedBox(height: 8),
    OutlinedButton.icon(
      onPressed: () => pick(files.setLogo),
      icon: const Icon(Icons.image_outlined),
      label: Text(files.logo.existsSync() ? 'Zmień logo' : 'Dodaj logo'),
    ),
    if (files.logo.existsSync())
      TextButton(
        onPressed: () async {
          if (await confirm(context, 'Usunąć logo?')) {
            await run(() => files.logo.delete());
          }
        },
        child: const Text('Usuń logo'),
      ),
  ]);

  Widget attachments() => card('Załączniki', [
    const Text('Dołączane na końcu protokołu.'),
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
        for (final f in await openFiles(acceptedTypeGroups: [_images])) {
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
      person('Wykonujący pomiary (E)', 'inspector', 'E'),
      person('Sprawdzający (D)', 'supervisor', 'D'),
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
