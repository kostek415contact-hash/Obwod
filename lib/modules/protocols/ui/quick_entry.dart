import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/protocols/data/explain.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/instructions_screen.dart';

/// Kolejne punkty bez wyniku: wpisz odczyt, Enter i następny.
class QuickEntry extends StatefulWidget {
  const QuickEntry(
    this.app,
    this.p,
    this.test,
    this.points, {
    required this.save,
    super.key,
  });
  final AppData app;
  final Protocol p;
  final Test test;

  /// Punkty do uzupełnienia, według [Circuit.id].
  final List<String> points;
  final void Function(Circuit) save;

  /// Czego brakuje dla tego badania, w kolejności drzewa.
  static List<String> waiting(Protocol p, Test test) => [
    for (final c in p.ordered)
      if (switch (test) {
        Test.loop => c.zs == null,
        Test.rcd => c.testsRcd && c.rcdTime == null,
        Test.insulation => !c.isoShared && c.iso.isEmpty && c.riso == null,
        Test.continuity => c.pe == null,
      })
        c.id,
  ];

  @override
  State<QuickEntry> createState() => _QuickEntryState();
}

class _QuickEntryState extends State<QuickEntry> {
  int at = 0;
  final value = TextEditingController();
  final second = TextEditingController();
  final focus = FocusNode();

  @override
  void dispose() {
    value.dispose();
    second.dispose();
    focus.dispose();
    super.dispose();
  }

  Circuit get current =>
      widget.p.circuits.firstWhere((c) => c.id == widget.points[at]);

  /// Punkt z wpisanymi wartościami; null, gdy nie ma czego zapisać.
  Circuit? typed() {
    final c = Circuit.fromJson(current.toJson());
    final text = value.text.trim();
    switch (widget.test) {
      case Test.loop:
        c.zs = parseNumber(text);
        if (c.zs == null) return null;
      case Test.rcd:
        c.rcdTime = parseNumber(text);
        c.rcdTrip = parseNumber(second.text) ?? c.rcdTrip;
        if (c.rcdTime == null) return null;
      case Test.insulation:
        if (parseInsulation(text) == null) return null;
        for (final pair in isolationPairs(
          c.phases,
          widget.p.networkOf(c),
          pen: c.pen,
        )) {
          c.iso[pair] = text;
        }
      case Test.continuity:
        c.pe = parseNumber(text);
        if (c.pe == null) return null;
    }
    return c;
  }

  void next() {
    value.clear();
    second.clear();
    setState(() => at++);
    focus.requestFocus();
  }

  void enter() {
    final c = typed();
    if (c == null) return;
    widget.save(c);
    next();
  }

  Widget field(
    TextEditingController controller,
    String label, {
    bool first = false,
  }) => TextField(
    controller: controller,
    focusNode: first ? focus : null,
    autofocus: first,
    // znak „>” przy izolacji wymaga innej klawiatury
    keyboardType: widget.test == Test.insulation
        ? TextInputType.visiblePassword
        : const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: widget.test == Test.insulation
        ? insulationInput
        : decimalInput,
    textInputAction: TextInputAction.done,
    style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    onChanged: (_) => setState(() {}),
    // klawiatura zostaje otwarta na kolejny punkt
    onEditingComplete: enter,
  );

  @override
  Widget build(BuildContext context) {
    final done = at >= widget.points.length;
    final theme = Theme.of(context);
    Widget body() {
      if (done) {
        return Column(
          children: [
            const Text('Nie ma więcej punktów do uzupełnienia.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Wróć do protokołu'),
            ),
          ],
        );
      }
      final c = current;
      final preview = typed();
      final why = preview == null ? <String>[] : explain(widget.p, preview);
      final limit = widget.p.assessCircuit(c).zsMax;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${at + 1} z ${widget.points.length}   ${placeName(c.floor, c.room)}',
            style: theme.textTheme.bodySmall,
          ),
          Text(
            c.name.isEmpty ? 'Punkt bez nazwy' : c.name,
            style: theme.textTheme.headlineSmall,
          ),
          Text(switch (widget.test) {
            Test.loop =>
              'Zabezpieczenie '
                  '${protectionLabel(c.type, formatNumber(c.amps ?? c.ia))}, '
                  'dopuszczalnie ${formatNumber(limit, 3)} Ω',
            Test.rcd => 'RCD ${c.rcdMa} mA typ ${c.rcdType}',
            Test.insulation => 'Próba ${c.testVoltage} V',
            Test.continuity => 'Ciągłość przewodu ochronnego',
          }),
          const SizedBox(height: 12),
          field(value, switch (widget.test) {
            Test.loop => 'Zs [Ω]',
            Test.rcd => 'Czas zadziałania [ms]',
            Test.insulation => 'Wszystkie pary [MΩ], np. >999',
            Test.continuity => 'R PE [Ω]',
          }, first: true),
          // wstawia tylko do pola; zapis dopiero po „Dalej”
          if (widget.test == Test.insulation)
            QuickPicks(const ['>999', '>500', '>200'], (v) {
              setState(() => value.text = v);
            }, label: 'Odczyt'),
          if (widget.test == Test.rcd) ...[
            const SizedBox(height: 10),
            field(second, 'Prąd zadziałania [mA]'),
          ],
          const SizedBox(height: 8),
          Text(
            why.join('; '),
            style: TextStyle(color: theme.colorScheme.error),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton(onPressed: next, child: const Text('Pomiń')),
              const Spacer(),
              FilledButton(
                onPressed: preview == null ? null : enter,
                child: const Text('Dalej'),
              ),
            ],
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.test.label),
        actions: [
          IconButton(
            // zakładki badań nazywają się jak rozdziały instrukcji
            onPressed: () =>
                InstructionsScreen.show(context, widget.app, widget.test.name),
            icon: const Icon(Icons.menu_book_outlined),
            tooltip: 'Jak zmierzyć',
          ),
        ],
      ),
      // od góry, żeby klawiatura nie zasłaniała przycisków
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: body(),
          ),
        ),
      ),
    );
  }
}
