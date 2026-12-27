import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app.dart';
import '../../core/files.dart';
import '../../core/widgets.dart';
import '../boards/boards.dart';
import '../clients/client_picker.dart';
import '../clients/client_screen.dart';
import '../sync/presence.dart';
import 'circuit_editor.dart';
import 'protocol_files.dart';
import 'protocol_pdf.dart';
import 'protocols.dart';
import 'signature.dart';
import 'sonel.dart';
import 'protocols_screen.dart';

/// Każda zmiana zapisuje się od razu.
class ProtocolEditor extends StatefulWidget {
  const ProtocolEditor(this.app, this.protocol, {super.key});
  final AppData app;
  final Protocol protocol;
  @override
  State<ProtocolEditor> createState() => _ProtocolEditorState();
}

class _ProtocolEditorState extends State<ProtocolEditor> {
  late final presence = EditPresence(widget.app, 'protocol', p.id);

  @override
  void initState() {
    super.initState();
    presence.start();
  }

  @override
  void dispose() {
    presence.stop();
    super.dispose();
  }

  Protocol get p => widget.protocol;

  /// Odświeża pole daty po wybraniu jej przyciskiem.
  int nextDatePicked = 0;

  void change([VoidCallback? update]) {
    setState(() => update?.call());
    widget.app.protocols.save(p);
  }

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

  Future<void> edit(Circuit circuit, {int? index}) async {
    final result = await Navigator.push<Circuit>(
      context,
      MaterialPageRoute(
        builder: (_) => CircuitEditor(p, circuit, presence: presence),
      ),
    );
    if (result == null || !mounted) return;
    change(() {
      if (index == null) {
        p.circuits.add(result);
      } else {
        p.circuits[index] = result;
      }
    });
  }

  /// Nowy obwód dziedziczy zabezpieczenia poprzedniego, bez wyników.
  Circuit next() {
    final last = p.circuits.lastOrNull;
    return last == null
        ? Circuit(amps: 16)
        : Circuit(
            room: last.room,
            breaker: last.breaker,
            pen: last.pen,
            phases: last.phases,
            rcdType: last.rcdType,
            type: last.type,
            amps: last.amps,
            ia: last.ia,
            testVoltage: last.testVoltage,
            rcdMa: last.rcdMa,
            selective: last.selective,
          );
  }

  Future<void> pdf() async {
    widget.app.protocols.save(p);
    final bytes = await buildProtocolPdf(
      protocol: p,
      client: widget.app.clients.byId(p.clientId),
      logo: await ProtocolFiles(widget.app.directory).logoBytes(),
      attachments: await ProtocolFiles(widget.app.directory).read(),
      setting: widget.app.settings.get,
      regular: await rootBundle.load('assets/fonts/DejaVuSans.ttf'),
      bold: await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'),
    );
    if (!mounted) return;
    final d = DateTime.fromMillisecondsSinceEpoch(p.createdAt);
    await deliverFile(
      context,
      'protokol-${d.year}-${d.month}-${d.day}-${p.id.substring(0, 4)}.pdf',
      bytes,
      'application/pdf',
    );
  }

  Future<void> sign() async {
    final result = await Navigator.push<Signature>(
      context,
      MaterialPageRoute(
        builder: (_) => SignatureScreen(
          name: widget.app.clients.byId(p.clientId)?.name ?? '',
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

  Widget signatureTile() {
    final any = Signature.decode(p.signature);
    final valid = p.signed;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.draw_outlined),
          title: Text(
            valid != null
                ? 'Podpisał(a): ${valid.name}, ${valid.date}'
                : 'Podpis klienta',
          ),
          subtitle: any != null && valid == null
              ? Text(
                  'Protokół zmienił się po podpisie, podpisz ponownie.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                )
              : null,
          onTap: sign,
          trailing: any == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Usuń podpis',
                  onPressed: () async {
                    if (!await confirm(context, 'Usunąć podpis klienta?')) {
                      return;
                    }
                    if (mounted) change(() => p.signature = '');
                  },
                ),
        ),
        if (valid != null)
          SizedBox(
            width: 240,
            height: 120,
            child: ColoredBox(
              color: Colors.white,
              child: CustomPaint(
                painter: SignaturePainter(valid.strokes, Colors.black),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> chooseClient() async {
    final choice = await pickClient(
      context,
      widget.app,
      allowNone: p.clientId != null,
    );
    if (choice != null && mounted) {
      change(() => p.clientId = choice.client?.id);
    }
  }

  Future<void> fromBoard() async {
    void say(String text) =>
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(text)));
    final id = p.clientId;
    if (id == null) return say('Najpierw wybierz klienta.');
    final boards = widget.app.boards.ofClient(id);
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
    if (board == null || !mounted) return;
    final added = board.circuits({for (final c in p.circuits) c.id});
    change(() => p.circuits.addAll(added));
    say(
      added.isEmpty
          ? 'Te obwody już są w protokole.'
          : 'Dodano obwodów: ${added.length}',
    );
  }

  Future<void> fromMeter() async {
    void say(String text) =>
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(text)));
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
      if (mounted) say(e.message);
      return;
    } finally {
      await temp.delete(recursive: true);
    }
    if (!mounted) return;
    final known = {for (final c in p.circuits) c.id};
    final added = data.circuits.where((c) => !known.contains(c.id)).toList();
    if (added.isEmpty) return say('Nie ma nowych pomiarów do dodania.');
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
    if (fuse == null || !mounted) return;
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
      '${data.earth.isEmpty ? '' : ' Uziemienie (${data.earth.join(', ')}) wpisz w uwagach.'}',
    );
  }

  Future<void> remove() async {
    if (!await confirm(context, 'Usunąć ten protokół?') || !mounted) return;
    widget.app.protocols.delete(p.id);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Protokół'),
        actions: [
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => edit(next()),
        icon: const Icon(Icons.add),
        label: const Text('Obwód'),
      ),
      body: EditArea(
        presence,
        ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: Text(
                widget.app.clients.byId(p.clientId)?.name ?? 'Wybierz klienta',
              ),
              onTap: chooseClient,
            ),
            field('Numer protokołu', p.number, (v) => p.number = v),
            field('Nazwa', p.title, (v) => p.title = v),
            field('Adres obiektu', p.place, (v) => p.place = v),
            field('Kto mierzył', p.inspector, (v) => p.inspector = v),
            extra('Numery uprawnień wykonującego', 'inspectorCert'),
            field(
              'Kto sprawdził (dozór)',
              p.supervisor,
              (v) => p.supervisor = v,
            ),
            extra('Numery uprawnień sprawdzającego', 'supervisorCert'),
            field('Przyrząd (producent i model)', p.meter, (v) => p.meter = v),
            extra('Numer seryjny przyrządu', 'meterSerial'),
            field('Pogoda', p.conditions, (v) => p.conditions = v),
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
                      final d = DateTime.fromMillisecondsSinceEpoch(
                        p.createdAt,
                      );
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
            field('Uwagi do orzeczenia', p.notes, (v) => p.notes = v, lines: 6),
            extra('Opis prac instalacyjnych', 'works'),
            extra('Ograniczenia przy pomiarach', 'limitations'),
            extra('Niezgodności z normami', 'deviations'),
            field(
              'Akty prawne i normy (po jednej w wierszu)',
              p.norms,
              (v) => p.norms = v,
              lines: 12,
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
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              children: [
                for (final n in networks)
                  ChoiceChip(
                    label: Text(n),
                    selected: p.network == n,
                    onSelected: (_) => change(() => p.network = n),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Poprawka 2/3 dla pętli zwarcia'),
              subtitle: const Text('Surowsza ocena: przewody nagrzewają się'),
              value: p.strict,
              onChanged: (v) => change(() => p.strict = v),
            ),
            Text(
              'Obwody: ${p.circuits.length}. Ocena: ${p.verdict.label}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: fromBoard,
                icon: const Icon(Icons.electrical_services),
                label: const Text('Wczytaj z rozdzielnicy'),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: fromMeter,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Import z MPI-520 (.val6)'),
              ),
            ),
            for (final (i, c) in p.circuits.indexed)
              Builder(
                builder: (context) {
                  final a = p.assessCircuit(c);
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        verdictIcon(a.verdict),
                        color: verdictColor(a.verdict),
                      ),
                      title: Text(
                        '${i + 1}. ${c.name.isEmpty ? 'Obwód' : c.name}',
                      ),
                      subtitle: Text(
                        [
                          if (c.zs != null)
                            'Zs ${formatNumber(c.zs)} / ${formatNumber(a.zsMax, 3)} Ω',
                          if (c.room.isNotEmpty) c.room,
                          if (c.rcdTime != null)
                            'RCD ${formatNumber(c.rcdTime, 0)} ms',
                          ...a.problems,
                        ].join(', '),
                      ),
                      onTap: () => edit(c, index: i),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Usuń obwód',
                        onPressed: () async {
                          if (await confirm(
                            context,
                            'Usunąć obwód ${i + 1}?',
                          )) {
                            change(() => p.circuits.removeAt(i));
                          }
                        },
                      ),
                    ),
                  );
                },
              ),
            const Divider(),
            signatureTile(),
          ],
        ),
      ),
    );
  }
}
