import 'package:flutter/material.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/photos/ui/photo_thumbnail.dart';

import 'package:obwod/modules/protocols/data/explain.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_list.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/measurement_tree.dart';
import 'package:obwod/modules/protocols/ui/pictures.dart';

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
    required this.onEdit,
    required this.onSeries,
    required this.onAdd,
    required this.onDuplicate,
    required this.onRemove,
    required this.imports,
    super.key,
  });
  final AppData app;
  final Protocol p;
  final VoidCallback onPictures, onData, onDescribe;
  final void Function(Test) onQuick;
  final void Function(VoidCallback) change;
  final void Function(Circuit) onEdit, onDuplicate, onRemove;
  final void Function(String floor, String room) onSeries, onAdd;

  /// Przyciski wczytywania z rozdzielnicy i miernika.
  final List<Widget> imports;

  @override
  State<Measurements> createState() => _MeasurementsState();
}

class _MeasurementsState extends State<Measurements> {
  Test test = Test.loop;

  /// Wybrana gałąź drzewa; null to wszystko.
  String? floor, room;

  /// Punkt, w którym stoi kursor w tabeli.
  String? selected;

  /// RCD i izolację mierzy się raz na wyłącznik i obwód, więc domyślnie widać
  /// tylko punkty z pomiarem.
  bool everyPoint = false;

  bool measured(Circuit c) => switch (test) {
    Test.rcd => c.testsRcd,
    Test.insulation => !c.isoShared,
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
      .where((o) => o.floor == c.floor && o.room == c.room)
      .toList();

  Future<void> fillDown(Circuit c) async {
    final targets = below(c);
    final device = c.breaker.isNotEmpty
        ? c.breaker
        : protectionLabel(c.type, formatNumber(c.amps ?? c.ia));
    if (!await confirm(
          context,
          'Przenieść zabezpieczenie $device i ustawienia RCD do punktów '
          'poniżej (${targets.length})? Odczyty się nie zmienią.',
        ) ||
        !mounted) {
      return;
    }
    widget.change(() {
      for (final t in targets) {
        // nowy obiekt, żeby pola tabeli pokazały nowe wartości
        final copy = Circuit.fromJson(t.toJson(), t.id);
        copySettings(c, copy);
        widget.p.circuits[widget.p.circuits.indexOf(t)] = copy;
      }
    });
  }

  Future<void> note(Circuit c) async {
    final v = await askFields(context, 'Uwaga do punktu ${c.name}', {
      'Uwaga': c.note,
    });
    if (v != null && mounted) widget.change(() => c.note = v[0]);
  }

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

  /// Układ sieci dla widocznych punktów: cały protokół, piętro albo
  /// pomieszczenie wybrane w drzewie.
  Widget networkButton() {
    final p = widget.p;
    final shown = [
      for (final c in p.circuits)
        if ((floor == null || c.floor == floor) &&
            (room == null || c.room == room))
          c,
    ];
    final used = {for (final c in shown) p.networkOf(c)};
    final label = used.length > 1 ? 'mieszany' : used.firstOrNull ?? p.network;
    return PopupMenuButton<String>(
      tooltip: 'Układ sieci dla widocznych punktów',
      onSelected: (n) => widget.change(() {
        if (floor == null) p.network = n;
        for (final c in shown) {
          c.network = n;
        }
      }),
      itemBuilder: (_) => [
        for (final n in networks) PopupMenuItem(value: n, child: Text(n)),
      ],
      child: Chip(
        avatar: const Icon(Icons.hub_outlined, size: 18),
        label: Text('Układ: $label'),
      ),
    );
  }

  Widget toolbar({required bool wide}) {
    final c = wide ? current : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (!wide) chips(),
          FilledButton.tonalIcon(
            onPressed: () => widget.onQuick(test),
            icon: const Icon(Icons.bolt),
            label: const Text('Szybkie wpisywanie'),
          ),
          if (wide)
            FilledButton.icon(
              onPressed: () => widget.onAdd(floor ?? '', room ?? ''),
              icon: const Icon(Icons.add),
              label: const Text('Punkt'),
            ),
          OutlinedButton.icon(
            onPressed: () => widget.onSeries(floor ?? '', room ?? ''),
            icon: const Icon(Icons.playlist_add),
            label: const Text('Seria'),
          ),
          networkButton(),
          OutlinedButton.icon(
            onPressed: widget.onDescribe,
            icon: const Icon(Icons.edit_note),
            label: const Text('Z opisu'),
          ),
          if (wide) ...[
            OutlinedButton.icon(
              onPressed: c == null ? null : () => widget.onDuplicate(c),
              icon: const Icon(Icons.copy),
              label: const Text('Powiel'),
            ),
            Tooltip(
              message: 'Przenosi zabezpieczenie w dół, bez odczytów',
              child: OutlinedButton.icon(
                onPressed: c == null || below(c).isEmpty
                    ? null
                    : () => fillDown(c),
                icon: const Icon(Icons.vertical_align_bottom),
                label: const Text('Wypełnij w dół'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: c == null ? null : () => note(c),
              icon: const Icon(Icons.sticky_note_2_outlined),
              label: const Text('Uwaga'),
            ),
          ],
          ...widget.imports,
        ],
      ),
    );
  }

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

  /// Wyjaśnienie oceny zaznaczonego punktu albo pierwszego z błędem.
  Widget? problem(List<CircuitGroup> visible, Map<String, int> numbers) {
    final points = [?current, for (final g in visible) ...g.circuits];
    for (final c in points) {
      final why = explain(widget.p, c);
      if (why.isEmpty) continue;
      final error = Theme.of(context).colorScheme.error;
      return Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: error),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'Punkt ${numbers[c.id]} ${c.name}: ${why.join('; ')}',
          style: TextStyle(color: error),
        ),
      );
    }
    return null;
  }

  /// Czego brakuje, choć punkty na to liczą.
  Widget missing() {
    final all = missingShared(widget.p.circuits);
    if (all.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Text(
        all.join('. '),
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }

  /// Granica dla ciągłości: bez niej odczyty są tylko zapisane.
  Widget limit() {
    final p = widget.p;
    void set(String v) => widget.change(
      () => v.isEmpty ? p.forms.remove('limit.pe') : p.forms['limit.pe'] = v,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Dopuszczalne R PE:'),
          for (final v in const ['0,5', '1', '2'])
            ChoiceChip(
              label: Text('$v Ω'),
              selected: p.forms['limit.pe'] == v,
              onSelected: (on) => set(on ? v : ''),
            ),
          ActionChip(
            label: Text(
              const [null, '0,5', '1', '2'].contains(p.forms['limit.pe'])
                  ? 'inna'
                  : '${p.forms['limit.pe']} Ω',
            ),
            onPressed: () async {
              final v = await askFields(context, 'Dopuszczalne R PE', {
                'Ω (puste: bez oceny)': p.forms['limit.pe'] ?? '',
              });
              if (v != null && mounted) set(v[0].trim());
            },
          ),
        ],
      ),
    );
  }

  Widget pictures() {
    final place = placeName(floor ?? '', room ?? '');
    final photos = protocolPhotos(
      widget.app,
      widget.p,
    ).where((ph) => place.isEmpty || ph.room.startsWith(place)).take(6);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Zdjęcia i rysunki${place.isEmpty ? '' : ' · $place'}',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          for (final ph in photos)
            PhotoThumbnail(widget.app, ph, onClosed: () => setState(() {})),
          PictureButtons(
            widget.app,
            widget.p,
            change: widget.change,
            place: place,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final groups = groupCircuits(p.circuits);
    // wybrana gałąź mogła zniknąć po zmianie nazwy albo usunięciu
    if (floor != null && !groups.any(shows)) floor = room = null;
    final numbers = {for (final (i, c) in p.ordered.indexed) c.id: i + 1};
    return LayoutBuilder(
      builder: (context, size) {
        final visible = narrowed(groups.where(shows).toList());
        if (size.maxWidth < 900) {
          return CircuitList(
            p,
            narrowed(groups),
            test,
            numbers: numbers,
            header: [
              toolbar(wide: false),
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
          );
        }
        final why = problem(visible, numbers);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            const VerticalDivider(width: 1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  toolbar(wide: true),
                  path(),
                  missing(),
                  hidden(),
                  if (test == Test.continuity) limit(),
                  Expanded(
                    child: CircuitTable(
                      p,
                      own: ownProtections([...widget.app.protocols.all(), p]),
                      visible,
                      test,
                      numbers: numbers,
                      selected: selected,
                      onSelect: (c) {
                        if (selected != c.id) setState(() => selected = c.id);
                      },
                      change: widget.change,
                      onEdit: widget.onEdit,
                      onDuplicate: widget.onDuplicate,
                      onRemove: widget.onRemove,
                    ),
                  ),
                  ?why,
                  // na niskim oknie miejsce zostaje dla tabeli
                  if (size.maxHeight > 520) pictures(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
