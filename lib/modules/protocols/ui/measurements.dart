import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/photos/ui/photo_thumbnail.dart';

import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/ui/instructions_screen.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_list.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/measurement_tree.dart';
import 'package:obwod/modules/protocols/ui/pictures.dart';
import 'package:obwod/modules/protocols/ui/merge_points.dart';
import 'package:obwod/modules/protocols/ui/rcd_tree_view.dart';
import 'package:obwod/modules/protocols/ui/new_point.dart';
import 'package:obwod/modules/protocols/ui/point_panel.dart';
import 'package:obwod/modules/protocols/ui/selection_bar.dart';
import 'package:obwod/modules/protocols/data/bulk.dart';
import 'package:obwod/modules/protocols/data/merge.dart';

part 'measurements_toolbar.dart';
part 'measurements_panels.dart';
part 'measurements_selection.dart';
part 'measurements_inline.dart';

/// Zakładka pomiarów: na dużym ekranie drzewo i tabela, na telefonie lista
/// punktów pogrupowana tak jak drzewo.
class Measurements extends StatefulWidget {
  const Measurements(
    this.app,
    this.p, {
    required this.onQuick,
    required this.onDescribe,
    required this.onPictures,
    required this.onData,
    required this.change,
    required this.typed,
    required this.onEdit,
    required this.onSeries,
    required this.onAdd,
    required this.onDuplicate,
    required this.onRemove,
    required this.imports,
    required this.saveSet,
    required this.selecting,
    super.key,
  });
  final AppData app;
  final Protocol p;
  final VoidCallback onPictures, onData, onDescribe;
  final void Function(Test) onQuick;
  final VoidCallback saveSet;

  /// Czy trwa zaznaczanie: przycisk „Punkt” nie zasłania wtedy paska.
  final ValueNotifier<bool> selecting;
  final void Function(VoidCallback) change, typed;
  final void Function(Circuit) onEdit, onDuplicate, onRemove;
  final void Function(String floor, String room) onSeries, onAdd;

  /// Wczytywanie punktów: ze starego protokołu, rozdzielnicy i miernika.
  final List<(IconData, String, VoidCallback)> imports;

  @override
  State<Measurements> createState() => _MeasurementsState();
}

class _MeasurementsState extends State<Measurements> {
  /// [setState] dla części ekranu w osobnych plikach.
  void update(VoidCallback f) => setState(f);

  Test test = Test.loop;

  /// Wybrana gałąź drzewa; null to wszystko.
  String? floor, room;

  /// Punkty zaznaczone do połączenia; null, gdy się nie zaznacza.
  Set<String>? marked;

  void mark(Circuit c) {
    final set = {...?marked};
    set.contains(c.id) ? set.remove(c.id) : set.add(c.id);
    select(set.isEmpty ? null : set);
  }

  void select(Set<String>? points) {
    widget.selecting.value = points != null;
    setState(() => marked = points);
  }

  /// Pole nowego punktu i pomieszczenie wybrane przyciskiem „punkt tutaj”.
  final newName = TextEditingController();
  final newFocus = FocusNode();
  (String, String)? addAt;

  @override
  void dispose() {
    newName.dispose();
    newFocus.dispose();
    super.dispose();
  }

  /// Podpowiedzi łączenia faz, z których użytkownik zrezygnował.
  final dismissed = <String>{};

  @override
  void initState() {
    super.initState();
    // po powrocie na zakładkę nic nie jest zaznaczone
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.selecting.value = false,
    );
  }

  /// Punkt, w którym stoi kursor w tabeli.
  String? selected;

  /// RCD i izolację mierzy się raz na wyłącznik i obwód, więc domyślnie widać
  /// tylko punkty z pomiarem.
  bool everyPoint = false;

  /// Drzewo różnicówek i obwodów; bez niego dawne widoki (arkusz i listy).
  bool tree = true;

  /// Na dużym ekranie domyślnie arkusz: wszystkie pomiary w jednym wierszu.
  bool sheet = true;

  /// Starsze protokoły klienta do ostrzeżeń o nietypowym wyniku.
  late final older = earlier(widget.p, widget.app.protocols.peek());

  bool measured(Circuit c) => switch (test) {
    Test.rcd => c.testsRcd,
    Test.insulation => !c.isoShared,
    Test.loop => !(c.noLoop && c.zs == null),
    _ => true,
  };

  List<CircuitGroup> narrowed(List<CircuitGroup> groups) => [
    for (final g in groups)
      if (everyPoint)
        g
      else if (g.circuits.where(measured).toList() case final points
          when points.isNotEmpty)
        (floor: g.floor, room: g.room, circuits: points),
  ];

  /// Przełącznik, gdy część punktów jest schowana albo pokazana na życzenie.
  Widget hidden() {
    final skipped = widget.p.circuits.where((c) => !measured(c)).length;
    if (skipped == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FilterChip(
          label: Text('Pokaż też punkty bez pomiaru ($skipped)'),
          selected: everyPoint,
          onSelected: (v) => setState(() => everyPoint = v),
        ),
      ),
    );
  }

  bool shows(CircuitGroup g) =>
      (floor == null || g.floor == floor) && (room == null || g.room == room);

  Circuit? get current =>
      widget.p.circuits.where((c) => c.id == selected).firstOrNull;

  /// Punkty poniżej zaznaczonego w tym samym pomieszczeniu.
  List<Circuit> below(Circuit c) => widget.p.circuits
      .skip(widget.p.circuits.indexOf(c) + 1)
      .where((o) => o.level == c.level && o.room == c.room)
      .toList();

  Widget chips() => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final t in Test.values)
        ChoiceChip(
          label: Text(t.label),
          selected: test == t,
          onSelected: (_) => setState(() => test = t),
        ),
    ],
  );

  Widget sheetSwitch() => Tooltip(
    message:
        'Wszystkie pomiary punktu w jednym wierszu. Wyłącz, żeby zobaczyć '
        'drzewo i pełne kolumny jednego badania.',
    child: FilterChip(
      label: const Text('Arkusz'),
      selected: sheet,
      onSelected: (v) => setState(() => sheet = v),
    ),
  );

  /// Ścieżka wybranej gałęzi, np. „Pętla zwarcia › Parter › Kuchnia”.
  Widget path() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
    child: Text(
      [
            test.label,
            if (floor?.isNotEmpty ?? false) floor!,
            if (room?.isNotEmpty ?? false) room!,
          ].join(' › ') +
          '   ·   układ ${widget.p.usedNetworks.join(', ')}   ·   ocena: ${widget.p.verdict.label}',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final groups = groupCircuits(p.circuits);
    // wybrana gałąź mogła zniknąć po zmianie nazwy albo usunięciu
    if (floor != null && !groups.any(shows)) floor = room = null;
    final numbers = {for (final (i, c) in p.ordered.indexed) c.id: i + 1};
    return LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= 900;
        // drzewo ma własne przyciski dodawania, więc pływający „Punkt” znika
        final own = (tree && p.circuits.isNotEmpty) || marked != null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.selecting.value = own;
        });
        if (tree && p.circuits.isNotEmpty) {
          return CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.f1): () =>
                  InstructionsScreen.show(context, widget.app, test.name),
            },
            child: Focus(
              autofocus: true,
              child: RcdTreeView(
                p,
                protocols: widget.app.protocols.peek(),
                change: widget.change,
                typed: widget.typed,
                onMore: widget.onEdit,
                onDuplicate: widget.onDuplicate,
                onRemove: widget.onRemove,
                header: (add) => [treeBar(add), suggestion()],
              ),
            ),
          );
        }
        final visible = wide && sheet
            ? groups.where(shows).toList()
            : narrowed(groups.where(shows).toList());
        if (!wide) {
          final list = CircuitList(
            p,
            narrowed(groups),
            test,
            numbers: numbers,
            header: [
              toolbar(wide: false),
              suggestion(),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: Text(
                  'Punkty: ${p.circuits.length}. Ocena: ${p.verdict.label}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              missing(),
              hidden(),
              if (test == Test.continuity) limit(),
            ],
            onEdit: widget.onEdit,
            onAdd: widget.onAdd,
            onDuplicate: widget.onDuplicate,
            onRemove: widget.onRemove,
            marked: marked,
            onMark: mark,
            onProtection: (c, rcd) => showPointPanel(
              context,
              p,
              c,
              widget.change,
              rcd: rcd,
              onMore: () => widget.onEdit(c),
            ),
            footer: [
              if (marked == null && p.circuits.isNotEmpty)
                newPoint(
                  narrowed(groups).lastOrNull ?? groups.last,
                  wide: false,
                ),
            ],
          );
          return Column(
            children: [
              Expanded(child: list),
              if (marked != null) selectionBar(wide: false),
            ],
          );
        }
        final why = problem(visible, numbers);
        final unusual = odd(visible, numbers);
        final layout = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // arkusz potrzebuje całej szerokości
            if (!sheet)
              SizedBox(
                width: 250,
                child: MeasurementTree(
                  p,
                  groups,
                  test: test,
                  floor: floor,
                  room: room,
                  pictures: p.pictures.length,
                  onSelect: (t, f, r) => setState(() {
                    test = t;
                    floor = f;
                    room = r;
                    selected = null;
                  }),
                  onPictures: widget.onPictures,
                  onData: widget.onData,
                ),
              ),
            if (!sheet) const VerticalDivider(width: 1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  toolbar(wide: true),
                  if (!sheet) path(),
                  suggestion(),
                  missing(),
                  if (!sheet) hidden(),
                  if (!sheet && test == Test.continuity) limit(),
                  Expanded(
                    child: p.circuits.isEmpty
                        ? emptyState()
                        : CircuitTable(
                            p,
                            own: ownProtections([
                              ...widget.app.protocols.peek(),
                              p,
                            ]),
                            visible,
                            test,
                            sheet: sheet,
                            numbers: numbers,
                            selected: selected,
                            onSelect: (c) {
                              if (selected != c.id)
                                setState(() => selected = c.id);
                            },
                            change: widget.change,
                            typed: widget.typed,
                            onEdit: widget.onEdit,
                            onDuplicate: widget.onDuplicate,
                            onRemove: widget.onRemove,
                            marked: marked,
                            onMark: mark,
                            onDropped: (from, to) => merge([to, from]),
                            menu: rowMenu,
                            addRow: (g) =>
                                marked == null && isTarget(g, visible)
                                ? newPoint(g)
                                : null,
                            onHere: addHere,
                            onRename: renamePlace,
                          ),
                  ),
                  ?why,
                  ?unusual,
                  // na niskim oknie miejsce zostaje dla tabeli
                  if (marked != null)
                    selectionBar(wide: true)
                  else if (sheet)
                    footer(visible)
                  else if (size.maxHeight > 520)
                    pictures(),
                ],
              ),
            ),
          ],
        );
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
                widget.onAdd(floor ?? '', room ?? ''),
            const SingleActivator(
              LogicalKeyboardKey.keyN,
              control: true,
              shift: true,
            ): () =>
                widget.onSeries(floor ?? '', room ?? ''),
            const SingleActivator(LogicalKeyboardKey.keyD, control: true): () {
              if (current case final c?) widget.onDuplicate(c);
            },
            if (marked != null)
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  select(null),
            const SingleActivator(LogicalKeyboardKey.f1): () =>
                InstructionsScreen.show(context, widget.app, test.name),
          },
          child: Focus(autofocus: true, child: layout),
        );
      },
    );
  }
}
