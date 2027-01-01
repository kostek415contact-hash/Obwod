import 'dart:io';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:obwod/modules/protocols/data/signature.dart';
import 'package:obwod/modules/protocols/ui/performer_picks.dart';
import 'package:obwod/modules/protocols/ui/usb_warning.dart';
import 'package:obwod/modules/protocols/ui/pdf_pages.dart';
import 'package:obwod/modules/protocols/ui/pdf_choice.dart';
import 'package:obwod/modules/protocols/ui/protocol_qr.dart';
import 'package:obwod/modules/protocols/ui/help.dart';
import 'package:flutter/services.dart';

import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/modules/protocols/data/advice.dart';
import 'package:obwod/modules/protocols/data/describe.dart';
import 'package:obwod/modules/protocols/ui/describe_screen.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/clients/ui/client_picker.dart';
import 'package:obwod/modules/sync/data/presence.dart';
import 'package:obwod/modules/protocols/ui/circuit_editor.dart';
import 'package:obwod/modules/protocols/ui/costing_screen.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/modules/protocols/pdf/protocol_pdf.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_tree.dart';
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
import 'package:obwod/modules/protocols/ui/approval.dart';
import 'package:obwod/modules/protocols/ui/instructions_screen.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/series_dialog.dart';
import 'package:obwod/modules/protocols/ui/quick_add.dart';
import 'package:obwod/modules/protocols/ui/surveys.dart';
import 'package:obwod/modules/protocols/ui/files_section.dart';
import 'package:obwod/modules/protocols/data/defaults.dart';
import 'package:obwod/core/util/pdf_job.dart';
import 'package:obwod/core/ui/progress_dialog.dart';

part 'protocol_editor_points.dart';
part 'protocol_editor_document.dart';

part 'protocol_editor_steps.dart';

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
  /// [setState] dla części ekranu w osobnych plikach.
  void update(VoidCallback f) => setState(f);

  /// Nowy protokół zaczyna od danych, wypełniany od pomiarów.
  late final tabs = TabController(
    length: stepNames.length,
    vsync: this,
    initialIndex:
        p.circuits.isEmpty && p.forms.keys.every((k) => k.startsWith('client.'))
        ? 0
        : 2,
  )..addListener(() => setState(() {}));

  final selecting = ValueNotifier(false);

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
    // starsze protokoły dostają osobne różnicówki; podpisanych nie ruszamy
    if (!isLocked(widget.app, p) && p.signed == null) prepareRcd(p.circuits);
    last = snapshot();
    presence.start();
  }

  @override
  void dispose() {
    _refresh?.cancel();
    tabs.dispose();
    selecting.dispose();
    presence.stop();
    super.dispose();
  }

  Protocol get p => widget.protocol;

  /// Odświeża pole daty po wybraniu jej przyciskiem.
  int nextDatePicked = 0, weatherPicked = 0;

  void change([VoidCallback? update]) {
    _refresh?.cancel();
    final before = p.circuits.length;
    setState(() {
      update?.call();
      // wczytane punkty przychodzą czasem z RCD i pętlą w jednym
      if (p.circuits.length > before) prepareRcd(p.circuits);
    });
    _record();
  }

  Timer? _refresh;

  /// Pisanie w tabeli: zapis po każdym znaku, a oceny, ostrzeżenia i sumy po
  /// krótkiej przerwie. Przerysowanie całego ekranu przy każdym znaku zacinało.
  void typed(VoidCallback update) {
    update();
    _record();
    _refresh?.cancel();
    _refresh = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() {});
    });
  }

  /// Zapisuje protokół i zapamiętuje poprzedni stan do cofnięcia.
  void _record() {
    widget.app.protocols.save(p);
    final now = snapshot();
    if (now == last) return;
    undoSteps.add(last);
    if (undoSteps.length > 50) undoSteps.removeAt(0);
    last = now;
  }

  void undo() {
    if (undoSteps.isEmpty || !widget.app.access.edits('protocol')) return;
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
            own: ownProtections(widget.app.protocols.peek()),
            known: [
              for (final other in widget.app.protocols.peek())
                ...other.circuits,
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
          followRcd(p.circuits, p.circuits[i], saved);
          p.circuits[i] = saved;
        }
        prepareRcd(p.circuits);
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

  /// Odświeża pole uwag po dopisaniu zaleceń.
  int notesFilled = 0;

  void duplicate(Circuit c) => change(() {
    final at = p.circuits.indexOf(c);
    final next = followingName(p.circuits, c.name);
    p.circuits.insert(at + 1, c.blankCopy(name: next.isEmpty ? c.name : next));
  });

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

  void costing() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => CostingScreen(widget.app, p)),
  );

  @override
  Widget build(BuildContext context) {
    if (isLocked(widget.app, p)) {
      return LockedProtocol(widget.app, p, change: change, onPdf: pdf);
    }
    final rail = MediaQuery.sizeOf(context).width >= railFrom;
    final page = Scaffold(
      appBar: AppBar(
        title: Text(rail ? stepNames[tabs.index] : 'Protokół'),
        bottom: rail ? null : StepBar(p, tabs),
        actions: [
          helpMenu(),
          IconButton(
            onPressed: () => showProtocolQr(context, widget.app, p),
            icon: const Icon(Icons.qr_code_2),
            tooltip: 'Kod QR',
          ),
          if (!rail && widget.app.access.edits('protocol'))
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
          : ValueListenableBuilder(
              valueListenable: selecting,
              builder: (_, on, button) =>
                  on ? const SizedBox.shrink() : button!,
              child: FloatingActionButton.extended(
                onPressed: add,
                icon: const Icon(Icons.add),
                label: const Text('Punkt'),
              ),
            ),
      bottomNavigationBar: rail ? null : StepFooter(tabs),
      body: EditArea(
        presence,
        TabBarView(
          controller: tabs,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            data(),
            SurveysTab(p, change: change, inspection: true, app: widget.app),
            measurements(),
            SurveysTab(
              p,
              change: change,
              inspection: false,
              app: widget.app,
              older: widget.app.protocols.peek(),
            ),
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
                onCosting: widget.app.access.edits('quote') ? costing : null,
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
}
