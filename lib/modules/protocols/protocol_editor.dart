import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app.dart';
import '../../core/files.dart';
import '../../core/widgets.dart';
import 'circuit_editor.dart';
import 'protocol_pdf.dart';
import 'protocols.dart';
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
  Protocol get p => widget.protocol;

  void change([VoidCallback? update]) {
    setState(() => update?.call());
    widget.app.protocols.save(p);
  }

  Widget field(
    String label,
    String value,
    ValueChanged<String> set, {
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: TextFormField(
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

  Future<void> edit(Circuit circuit, {int? index}) async {
    final result = await Navigator.push<Circuit>(
      context,
      MaterialPageRoute(builder: (_) => CircuitEditor(p, circuit)),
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

  @override
  Widget build(BuildContext context) {
    final clients = widget.app.clients.all();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Protokół'),
        actions: [
          IconButton(
            onPressed: pdf,
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'PDF',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => edit(next()),
        icon: const Icon(Icons.add),
        label: const Text('Obwód'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: clients.any((c) => c.id == p.clientId)
                  ? p.clientId
                  : null,
              decoration: const InputDecoration(
                labelText: 'Klient',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final c in clients)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => change(() => p.clientId = v),
            ),
          ),
          field('Numer protokołu', p.number, (v) => p.number = v),
          field('Nazwa', p.title, (v) => p.title = v),
          field('Adres obiektu', p.place, (v) => p.place = v),
          field(
            'Kto mierzył (z numerem uprawnień)',
            p.inspector,
            (v) => p.inspector = v,
          ),
          field('Kto sprawdził (dozór)', p.supervisor, (v) => p.supervisor = v),
          field(
            'Przyrząd, numer seryjny, data wzorcowania',
            p.meter,
            (v) => p.meter = v,
          ),
          field('Warunki pomiarów', p.conditions, (v) => p.conditions = v),
          field('Data następnego badania', p.nextDate, (v) => p.nextDate = v),
          field('Uwagi i zalecenia', p.notes, (v) => p.notes = v, lines: 6),
          field(
            'Normy (po jednej w wierszu)',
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
                        if (await confirm(context, 'Usunąć obwód ${i + 1}?')) {
                          change(() => p.circuits.removeAt(i));
                        }
                      },
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
