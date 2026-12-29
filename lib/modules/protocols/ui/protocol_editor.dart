import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:obwod/modules/protocols/ui/pdf_choice.dart';
import 'package:obwod/modules/protocols/ui/help.dart';
import 'package:flutter/services.dart';

import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/modules/protocols/data/advice.dart';
import 'package:obwod/modules/protocols/data/describe.dart';
import 'package:obwod/modules/protocols/ui/describe_screen.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/clients/ui/client_picker.dart';
import 'package:obwod/modules/sync/data/presence.dart';
import 'package:obwod/modules/protocols/ui/circuit_editor.dart';
import 'package:obwod/modules/protocols/ui/costing_screen.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/modules/protocols/pdf/protocol_pdf.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/signature.dart';
import 'package:obwod/modules/protocols/ui/protocol_imports.dart';
import 'package:obwod/modules/protocols/ui/signature_tile.dart';
import 'package:obwod/modules/protocols/ui/measurements.dart';
import 'package:obwod/modules/protocols/ui/pictures.dart';
import 'package:obwod/modules/protocols/ui/quick_entry.dart';
import 'package:obwod/modules/protocols/ui/old_points.dart';
import 'package:obwod/modules/protocols/ui/client_section.dart';
import 'package:obwod/modules/protocols/data/client_data.dart';
import 'package:obwod/modules/protocols/data/sets.dart';
import 'package:obwod/modules/protocols/ui/step_bar.dart';
import 'package:obwod/modules/protocols/ui/step_rail.dart';
import 'package:obwod/modules/protocols/ui/structure_screen.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';
import 'package:obwod/modules/protocols/ui/supply_section.dart';
import 'package:obwod/modules/protocols/ui/summary_step.dart';
import 'package:obwod/modules/protocols/ui/instructions_screen.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/series_dialog.dart';
import 'package:obwod/modules/protocols/ui/surveys.dart';
import 'package:obwod/modules/protocols/ui/files_section.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/core/util/pdf_job.dart';
import 'package:obwod/core/ui/progress_dialog.dart';

/// Każda zmiana zapisuje się od razu.
class ProtocolEditor extends StatefulWidget {
  const ProtocolEditor(this.app, this.protocol, {super.key});
  final AppData app;
  final Protocol protocol;
  @override
  State<ProtocolEditor> createState() => _ProtocolEditorState();
}

class _ProtocolEditorState extends State<ProtocolEditor>
    with SingleTickerProviderStateMixin {
  /// Nowy protokół zaczyna od danych, wypełniany od pomiarów.
  late final tabs = TabController(
    length: stepNames.length,
    vsync: this,
    initialIndex:
        p.circuits.isEmpty && p.forms.keys.every((k) => k.startsWith('client.'))
        ? 0
        : 2,
  )..addListener(() => setState(() {}));

  late final presence = EditPresence(widget.app, 'protocol', p.id);

  /// Stan punktów i oględzin przed kolejnymi zmianami, do cofania.
  final undoSteps = <String>[];
  late String last;

  String snapshot() => jsonEncode({
    'circuits': [for (final c in p.circuits) c.toJson()],
    'forms': p.forms,
  });

  @override
  void initState() {
    super.initState();
    last = snapshot();
    presence.start();
  }

  @override
  void dispose() {
    tabs.dispose();
    presence.stop();
    super.dispose();
  }

  Protocol get p => widget.protocol;

  /// Odświeża pole daty po wybraniu jej przyciskiem.
  int nextDatePicked = 0, weatherPicked = 0;

  void change([VoidCallback? update]) {
    setState(() => update?.call());
    widget.app.protocols.save(p);
    final now = snapshot();
    if (now == last) return;
    undoSteps.add(last);
    if (undoSteps.length > 50) undoSteps.removeAt(0);
    last = now;
  }

  void undo() {
    if (undoSteps.isEmpty || widget.app.sync.role == 'viewer') return;
    final was = jsonDecode(undoSteps.removeLast()) as Map<String, dynamic>;
    setState(() {
      p.circuits
        ..clear()
        ..addAll([
          for (final c in was['circuits'] as List)
            Circuit.fromJson(c as Map<String, dynamic>),
        ]);
      p.forms
        ..clear()
        ..addAll((was['forms'] as Map).cast<String, String>());
    });
    last = snapshot();
    widget.app.protocols.save(p);
  }

  Future<void> search() async {
    final found = await findPoint(context, p);
    if (found == null || !mounted) return;
    tabs.animateTo(2);
    await edit(found);
  }

  Widget helpMenu() => PopupMenuButton<VoidCallback>(
    tooltip: 'Pomoc i narzędzia',
    icon: const Icon(Icons.menu_book_outlined),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: () => InstructionsScreen.show(context, widget.app),
        child: const Text('Instrukcje pomiarów'),
      ),
      PopupMenuItem(
        value: () => showStepHelp(context, tabs.index),
        child: const Text('Jak wypełnić ten krok'),
      ),
      PopupMenuItem(
        value: () => showShortcuts(context),
        child: const Text('Skróty klawiszowe'),
      ),
      PopupMenuItem(value: search, child: const Text('Szukaj punktu')),
      PopupMenuItem(
        value: undo,
        enabled: undoSteps.isNotEmpty,
        child: const Text('Cofnij zmianę'),
      ),
    ],
  );

  Widget field(
    String label,
    String value,
    ValueChanged<String> set, {
    int lines = 1,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: TextFormField(
      key: key,
      initialValue: value,
      minLines: 1,
      maxLines: lines,
      keyboardType: label.startsWith('Data') || label.endsWith('(dd.mm.rrrr)')
          ? TextInputType.datetime
          : null,
      // nazwiska i adres od wielkich liter
      textCapitalization: label.startsWith('Adres')
          ? TextCapitalization.words
          : label.startsWith('Numer')
          ? TextCapitalization.characters
          : TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) {
        set(v.trim());
        widget.app.protocols.save(p);
      },
    ),
  );

  Widget extra(String label, String key) =>
      field(label, p.text(key), (v) => p.extra[key] = v, lines: 4);

  /// Kto i czym mierzył w tym protokole.
  String who() {
    final lines = [
      if (p.inspector.isNotEmpty) 'Mierzył: ${p.inspector}',
      if (p.supervisor.isNotEmpty) 'Sprawdził: ${p.supervisor}',
      if (p.meter.isNotEmpty || p.text('meterSerial').isNotEmpty)
        [p.meter, p.text('meterSerial')].where((s) => s.isNotEmpty).join(', '),
    ];
    return lines.isEmpty
        ? 'Uzupełnij w „Danych do protokołów”'
        : lines.join('\n');
  }

  /// Stałe dane ustawia się w jednym miejscu; do istniejącego protokołu
  /// przepisują się dopiero po potwierdzeniu.
  Future<void> protocolData() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ProtocolDataScreen(widget.app)),
    );
    if (!mounted || !differsFromData(widget.app, p)) return;
    if (await confirm(context, 'Przepisać te dane do tego protokołu?') &&
        mounted) {
      change(() => applyProtocolData(widget.app, p));
    }
    if (mounted) setState(() {});
  }

  /// Odświeża pola po wstawieniu gotowego tekstu.
  int textPicked = 0;

  /// Pole tekstowe z gotowymi zdaniami do dopisania.
  List<Widget> ready(String label, String key, List<String> texts) => [
    field(
      label,
      p.text(key),
      (v) => p.extra[key] = v,
      lines: 6,
      key: ValueKey('$key$textPicked'),
    ),
    QuickPicks(texts, (v) {
      if (p.text(key).contains(v)) return;
      change(() {
        p.extra[key] = [p.text(key), v].where((s) => s.isNotEmpty).join('\n');
        textPicked++;
      });
    }),
  ];

  /// Otwiera punkt i przechodzi po kolejnych, póki użytkownik o to prosi.
  /// [added] to punkt, którego jeszcze nie ma w protokole.
  Future<void> edit(Circuit circuit, {bool added = false}) async {
    while (true) {
      final order = p.ordered;
      final at = order.indexWhere((c) => c.id == circuit.id);
      final result = await Navigator.push<(Circuit, int)>(
        context,
        MaterialPageRoute(
          builder: (_) => CircuitEditor(
            p,
            circuit,
            own: ownProtections(widget.app.protocols.all()),
            known: [
              for (final other in widget.app.protocols.all()) ...other.circuits,
            ],
            presence: presence,
            position: added ? order.length : at,
            count: order.length + (added ? 1 : 0),
          ),
        ),
      );
      if (result == null || !mounted) return;
      final (saved, step) = result;
      change(() {
        final i = p.circuits.indexWhere((c) => c.id == saved.id);
        if (i < 0) {
          p.circuits.add(saved);
        } else {
          p.circuits[i] = saved;
        }
        // nowy bezpiecznik to nowy pomiar izolacji
        if (saved.symbol != circuit.symbol || i < 0) {
          balanceInsulation(p.circuits);
        }
      });
      if (step == 0) return;
      // po zapisie punkt mógł zmienić pomieszczenie, więc liczymy od nowa
      final after = p.ordered;
      final next = after.indexWhere((c) => c.id == saved.id) + step;
      added = next >= after.length;
      circuit = added
          ? saved.blankCopy(name: followingName(p.circuits, saved.name))
          : after[next];
    }
  }

  /// Nowy punkt dziedziczy zabezpieczenia ostatniego w tym miejscu.
  void add([String? floor, String? room]) {
    final here = p.circuits.where(
      (c) => floor == null || (c.level == floor && c.room == room),
    );
    final last = here.lastOrNull ?? p.circuits.lastOrNull;
    final c =
        last?.blankCopy(
          name: here.isEmpty ? '' : followingName(p.circuits, last.name),
        ) ??
        Circuit(amps: 16);
    // w nowym miejscu to zwykle inny obwód
    if (here.isEmpty) {
      c
        ..isoShared = false
        ..symbol = nextSymbol(p.circuits);
    }
    if (floor != null) {
      c.level = floor;
      c.room = room ?? '';
    }
    edit(c, added: true);
  }

  Future<void> series(String floor, String room) async {
    final added = await askSeries(
      context,
      p,
      floor: floor,
      room: room,
      own: ownProtections([...widget.app.protocols.all(), p]),
      others: [
        ('Jeden punkt', () => add(floor, room)),
        ('Z jednego zdania', fromText),
        ('Ze starego protokołu', oldPoints),
        (
          'Z rozdzielnicy',
          () => importFromBoard(context, widget.app, p, change),
        ),
        ('Z MPI-520', () => importFromMeter(context, widget.app, p, change)),
      ],
    );
    if (added != null && mounted) change(() => p.circuits.addAll(added));
  }

  Future<void> fromText() async {
    final groups = await Navigator.push<List<PointGroup>>(
      context,
      MaterialPageRoute(builder: (_) => DescribeScreen(widget.app)),
    );
    if (groups != null && mounted) {
      change(() => p.circuits.addAll(buildPoints(groups, p)));
    }
  }

  Future<void> saveSet() async {
    final v = await askFields(context, 'Zestaw punktów bez odczytów', {
      'Nazwa zestawu': p.title,
    }, validate: (v) => v[0].trim().isEmpty ? 'Podaj nazwę.' : null);
    if (v == null || !mounted) return;
    savePointSet(widget.app, v[0].trim(), p);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Zapisano zestaw „${v[0].trim()}”.')),
    );
  }

  Future<void> oldPoints() async {
    final added = await Navigator.push<List<Circuit>>(
      context,
      MaterialPageRoute(builder: (_) => OldPointsScreen(widget.app, p)),
    );
    if (added != null && mounted) change(() => p.circuits.addAll(added));
  }

  /// Zalecenia z usterek; dopisują się po sprawdzeniu i tylko raz.
  Future<void> advise() async {
    final lines = [
      for (final line in advice(p))
        if (!p.notes.contains(line)) line,
    ];
    if (lines.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Nie ma nowych zaleceń.')));
      return;
    }
    final v = await askFields(context, 'Zalecenia: sprawdź i popraw', {
      'Dopisze się do uwag do orzeczenia': lines.join('\n'),
    }, lines: 10);
    if (v == null || !mounted || v[0].isEmpty) return;
    change(() {
      p.notes = p.notes.isEmpty ? v[0] : '${p.notes}\n${v[0]}';
      notesFilled++;
    });
  }

  /// Odświeża pole uwag po dopisaniu zaleceń.
  int notesFilled = 0;

  void duplicate(Circuit c) => change(() {
    final at = p.circuits.indexOf(c);
    final next = followingName(p.circuits, c.name);
    p.circuits.insert(at + 1, c.blankCopy(name: next.isEmpty ? c.name : next));
  });

  Future<void> removePoint(Circuit c) async {
    final name = c.name.isEmpty ? 'ten punkt' : c.name;
    if (await confirm(context, 'Usunąć $name?') && mounted) {
      change(() {
        handOver(p.circuits, c);
        p.circuits.remove(c);
      });
    }
  }

  Future<List<(String, Uint8List)>> pictures() async => [
    for (final ph in protocolPhotos(widget.app, p))
      if (widget.app.photos.file(ph).existsSync())
        (
          [ph.room, ph.note].where((s) => s.isNotEmpty).join(': '),
          await widget.app.photos.file(ph).readAsBytes(),
        ),
  ];

  Future<List<(String, Uint8List)>> ownAttachments() async => [
    for (final ph in protocolPhotos(widget.app, p, p.attachments))
      if (widget.app.photos.file(ph).existsSync())
        (
          ph.note.isEmpty ? 'Załącznik' : ph.note,
          await widget.app.photos.file(ph).readAsBytes(),
        ),
  ];

  Future<void> quick(Test test) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => QuickEntry(
        widget.app,
        p,
        test,
        QuickEntry.waiting(p, test),
        save: (c) => change(() {
          final i = p.circuits.indexWhere((o) => o.id == c.id);
          if (i >= 0) p.circuits[i] = c;
        }),
      ),
    ),
  );

  /// Lista braków przed wydrukiem; true, gdy można tworzyć PDF.
  Future<bool> checked() async {
    final missing = gaps(p);
    if (missing.isEmpty) return true;
    final choice = await showDialog<Object>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Do uzupełnienia: ${missing.length}'),
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final g in missing)
                ListTile(
                  dense: true,
                  title: Text(g.text),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(context, g),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Wróć'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Utwórz mimo to'),
          ),
        ],
      ),
    );
    if (choice == true) return true;
    if (choice is Gap && mounted) {
      final point = choice.circuit;
      if (point != null) {
        await edit(point);
      } else {
        tabs.animateTo(stepOf(choice));
      }
    }
    return false;
  }

  Future<void> pdf() async {
    widget.app.protocols.save(p);
    if (!await checked() || !mounted) return;
    final short = await askPdfKind(context);
    if (short == null || !mounted) return;
    final bytes = await withProgress(context, 'Tworzę PDF…', (report) async {
      final files = ProtocolFiles(widget.app.directory);
      final job = protocolPdfJob(
        protocol: p,
        client: protocolClient(p, widget.app.clients.byId(p.clientId)),
        settings: {
          for (final k in documentSettings) k: widget.app.settings.get(k),
        },
        logo: await files.logoBytes(),
        attachments: [...await files.read(), ...await ownAttachments()],
        pictures: await pictures(),
        regular: await rootBundle.load('assets/fonts/DejaVuSans.ttf'),
        bold: await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'),
        short: short,
      );
      return inBackground(job, report);
    });
    if (bytes == null) return;
    if (!mounted) return;
    final d = DateTime.fromMillisecondsSinceEpoch(p.createdAt);
    await showPdf(
      context,
      'protokol-${d.year}-${d.month}-${d.day}-${p.id.substring(0, 4)}'
      '${short ? '-skrocony' : ''}.pdf',
      bytes,
    );
  }

  Future<void> sign() async {
    final result = await Navigator.push<Signature>(
      context,
      MaterialPageRoute(
        builder: (_) => SignatureScreen(
          name:
              protocolClient(p, widget.app.clients.byId(p.clientId))?.name ??
              '',
          print: p.fingerprint,
          administrator: [
            widget.app.settings.get('company'),
            widget.app.settings.get('address'),
          ].where((s) => s.isNotEmpty).join(', '),
          statement:
              'Potwierdzam odbiór protokołu'
              '${p.number.isEmpty ? '' : ' nr ${p.number}'}'
              ' (obwodów: ${p.circuits.length}).',
        ),
      ),
    );
    if (result != null && mounted) change(() => p.signature = result.encode());
  }

  Future<void> chooseClient() async {
    final choice = await pickClient(
      context,
      widget.app,
      allowNone: p.clientId != null,
    );
    if (choice != null && mounted) {
      change(() {
        // dane poprzedniego klienta nie mogą przejść na nowego
        if (choice.client?.id != p.clientId) useCard(p);
        p.clientId = choice.client?.id;
      });
      // zdjęcia idą za protokołem do galerii nowego klienta
      for (final ph in protocolPhotos(widget.app, p)) {
        widget.app.photos.save(ph..clientId = p.clientId ?? '');
      }
    }
  }

  Future<void> remove() async {
    if (!await confirm(context, 'Usunąć ten protokół?') || !mounted) return;
    widget.app.protocols.delete(p.id);
    Navigator.pop(context);
  }

  Future<void> fix(Gap g) async {
    if (g.circuit case final point?) {
      await edit(point);
    } else {
      tabs.animateTo(stepOf(g));
    }
  }

  void costing() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => CostingScreen(widget.app, p)),
  );

  @override
  Widget build(BuildContext context) {
    final rail = MediaQuery.sizeOf(context).width >= railFrom;
    final page = Scaffold(
      appBar: AppBar(
        title: Text(rail ? stepNames[tabs.index] : 'Protokół'),
        bottom: rail ? null : StepBar(p, tabs),
        actions: [
          helpMenu(),
          if (!rail && widget.app.sync.role != 'viewer')
            IconButton(
              onPressed: costing,
              icon: const Icon(Icons.request_quote_outlined),
              tooltip: 'Wycena pomiarów',
            ),
          if (!rail)
            IconButton(
              onPressed: pdf,
              icon: const Icon(Icons.picture_as_pdf),
              tooltip: 'PDF',
            ),
          IconButton(
            onPressed: remove,
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Usuń protokół',
          ),
        ],
      ),
      // na dużym ekranie „Punkt” jest w pasku nad tabelą
      floatingActionButton:
          tabs.index != 2 || MediaQuery.sizeOf(context).width >= 900
          ? null
          : FloatingActionButton.extended(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: const Text('Punkt'),
            ),
      bottomNavigationBar: rail ? null : StepFooter(tabs),
      body: EditArea(
        presence,
        TabBarView(
          controller: tabs,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            data(),
            SurveysTab(p, change: change, inspection: true),
            measurements(),
            SurveysTab(p, change: change, inspection: false),
            PicturesTab(widget.app, p, change: change),
            summary(),
          ],
        ),
      ),
    );
    final screen = !rail
        ? page
        : Row(
            children: [
              StepRail(
                p,
                tabs,
                onStructure: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        StructureScreen(p, change: change, onSeries: series),
                  ),
                ),
                onInstructions: () =>
                    InstructionsScreen.show(context, widget.app),
                onCosting: widget.app.sync.role == 'viewer' ? null : costing,
                onPdf: pdf,
              ),
              Expanded(child: page),
            ],
          );
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
    ];
    return CallbackShortcuts(
      bindings: {
        for (final (i, key) in digits.indexed)
          SingleActivator(key, control: true): () => tabs.animateTo(i),
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): pdf,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): search,
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): undo,
        const SingleActivator(LogicalKeyboardKey.f1): () =>
            InstructionsScreen.show(
              context,
              widget.app,
              tabs.index == 3 ? 'earth' : 'start',
            ),
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent || event.character != '?' || isTyping()) {
            return KeyEventResult.ignored;
          }
          showShortcuts(context);
          return KeyEventResult.handled;
        },
        child: screen,
      ),
    );
  }

  Widget measurements() => Measurements(
    widget.app,
    p,
    onQuick: quick,
    onDescribe: fromText,
    saveSet: saveSet,
    onPictures: () => tabs.animateTo(4),
    onData: () => tabs.animateTo(0),
    change: change,
    onEdit: edit,
    onSeries: series,
    onAdd: add,
    onDuplicate: duplicate,
    onRemove: removePoint,
    imports: [
      (Icons.history, 'Ze starego protokołu', oldPoints),
      (
        Icons.electrical_services,
        'Z rozdzielnicy',
        () => importFromBoard(context, widget.app, p, change),
      ),
      (
        Icons.upload_file_outlined,
        'Z MPI-520 (.val6)',
        () => importFromMeter(context, widget.app, p, change),
      ),
    ],
  );

  List<Widget> objectFields() => [
    ClientSection(widget.app, p, onChoose: chooseClient, change: change),
    field('Numer protokołu', p.number, (v) => p.number = v),
    field('Nazwa', p.title, (v) => p.title = v),
    field('Adres obiektu', p.place, (v) => p.place = v),
    const Padding(
      padding: EdgeInsets.only(top: 4),
      child: Text('Puste: obiekt pod adresem klienta.'),
    ),
  ];

  List<Widget> performerFields() => [
    const SizedBox(height: 10),
    Card(
      child: ListTile(
        leading: const Icon(Icons.badge_outlined),
        title: const Text('Wykonawcy, przyrząd i normy'),
        subtitle: Text(who()),
        trailing: const Icon(Icons.chevron_right),
        onTap: protocolData,
      ),
    ),
    if (meters(widget.app).length > 1) ...[
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Miernik'),
          for (final m in meters(widget.app))
            ChoiceChip(
              label: Text(m.name),
              selected: p.text('meterSerial') == m.serial,
              onSelected: (_) => change(() => useMeter(p, m)),
            ),
        ],
      ),
    ],
  ];

  List<Widget> testFields() => [
    field(
      'Pogoda',
      p.conditions,
      (v) => p.conditions = v,
      key: ValueKey('weather$weatherPicked'),
    ),
    QuickPicks(
      const ['słonecznie, sucho', 'pochmurno', 'deszcz', 'mróz'],
      (v) => change(() {
        p.conditions = v;
        weatherPicked++;
      }),
    ),
    const SizedBox(height: 10),
    Wrap(
      spacing: 6,
      children: [
        for (final k in testKinds)
          ChoiceChip(
            label: Text('badanie $k'),
            selected: p.testKind == k,
            onSelected: (_) => change(() => p.testKind = k),
          ),
      ],
    ),
    const SizedBox(height: 10),
    Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('Instalacja'),
        for (final k in installations)
          ChoiceChip(
            label: Text(k),
            selected: p.installation == k,
            onSelected: (_) => change(() => p.installation = k),
          ),
      ],
    ),
  ];

  Widget strictSwitch() => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Poprawka 2/3 dla pętli zwarcia'),
    subtitle: const Text('Surowsza ocena: przewody nagrzewają się'),
    value: p.strict,
    onChanged: (v) => change(() => p.strict = v),
  );

  Widget data() => MediaQuery.sizeOf(context).width >= railFrom
      ? TwoColumns(
          [
            Section('Obiekt', [...objectFields(), ...testFields()]),
          ],
          [
            Section('Wykonawcy i przyrząd', [
              ...performerFields(),
              strictSwitch(),
            ]),
            SupplySection(p, older: widget.app.protocols.all(), change: change),
          ],
        )
      : Narrow(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            children: [
              ...objectFields(),
              ...performerFields(),
              ...testFields(),
              strictSwitch(),
            ],
          ),
        );

  Widget summary() => SummaryStep(
    p,
    onFix: fix,
    onStep: tabs.animateTo,
    onPdf: pdf,
    children: [
      field(
        'Data następnego badania (dd.mm.rrrr)',
        p.nextDate,
        (v) => p.nextDate = v,
        key: ValueKey(nextDatePicked),
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final (label, years) in [('za rok', 1), ('za 5 lat', 5)])
            ActionChip(
              label: Text(label),
              onPressed: () => change(() {
                final d = DateTime.fromMillisecondsSinceEpoch(p.createdAt);
                p.nextDate = formatDay(
                  DateTime(
                    d.year + years,
                    d.month,
                    d.day,
                  ).millisecondsSinceEpoch,
                );
                nextDatePicked++;
              }),
            ),
        ],
      ),
      field(
        'Uwagi do orzeczenia',
        p.notes,
        (v) => p.notes = v,
        lines: 6,
        key: ValueKey('notes$notesFilled'),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: advise,
          icon: const Icon(Icons.edit_note),
          label: const Text('Dopisz zalecenia z usterek'),
        ),
      ),
      ...ready('Dopisek do orzeczenia', 'verdictNote', const [
        'Usterki należy usunąć i powtórzyć pomiary.',
        'Sprawdzać przyciskiem TEST wyłączniki różnicowoprądowe.',
        'Zaleca się modernizację instalacji z przewodem PEN.',
      ]),
      extra('Opis prac instalacyjnych', 'works'),
      ...ready('Ograniczenia przy pomiarach', 'limitations', const [
        'Brak dostępu do części pomieszczeń.',
        'Nie odłączano urządzeń wrażliwych.',
      ]),
      extra('Niezgodności z normami', 'deviations'),
      const Divider(),
      SignatureTile(
        p,
        onSign: sign,
        onRemove: () => change(() => p.signature = ''),
      ),
    ],
  );
}
