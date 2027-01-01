import 'package:flutter/material.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';
import 'package:obwod/modules/protocols/ui/device_panel.dart';
import 'package:obwod/modules/protocols/ui/point_panel.dart';

/// Od tej szerokości panel stoi obok drzewa; węziej wysuwa się od dołu.
const _sideFrom = 980.0;

/// Pozycja menu, której nie da się pomylić z nazwą rozdzielnicy.
const _newBoard = '\u001f';

/// Pomiary jako drzewo: różnicówki, za nimi obwody, osobno obwody bez RCD.
class RcdTreeView extends StatefulWidget {
  const RcdTreeView(
    this.p, {
    super.key,
    required this.change,
    required this.typed,
    required this.onMore,
    required this.onDuplicate,
    required this.onRemove,
    required this.header,
  });

  final Protocol p;
  final void Function(VoidCallback) change, typed;
  final void Function(Circuit) onMore, onDuplicate, onRemove;

  /// Pasek nad drzewem; dostaje przyciski dodawania.
  final List<Widget> Function(List<Widget> add) header;

  @override
  State<RcdTreeView> createState() => _RcdTreeViewState();
}

class _RcdTreeViewState extends State<RcdTreeView> {
  Protocol get p => widget.p;

  /// Wybrana rozdzielnica; nowa istnieje, póki nic w niej nie ma.
  String? board;

  /// Pozycja pokazana w panelu.
  String? selected;

  /// Obwody bez różnicówki zaznaczone do przypisania.
  final marked = <String>{};

  /// Okno od dołu, które trzeba odświeżać razem z drzewem.
  StateSetter? sheet;

  @override
  void didUpdateWidget(RcdTreeView old) {
    super.didUpdateWidget(old);
    final refresh = sheet;
    if (refresh != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && sheet == refresh) refresh(() {});
      });
    }
  }

  Circuit? byId(String? id) => p.circuits.where((c) => c.id == id).firstOrNull;

  String get current {
    final boards = boardsOf(p.circuits);
    final chosen = board;
    return chosen != null ? chosen : boards.first;
  }

  /// Nowy obwód pod [device] albo bez różnicówki.
  void addCircuit(Circuit? device) {
    final here = [
      for (final c in p.circuits)
        if (c.board == current) c,
    ];
    final last = here.where((c) => !rcdOnly(c)).lastOrNull ?? here.lastOrNull;
    final c = nextPoint(here, level: last?.level ?? '', room: last?.room ?? '');
    c
      // każdy obwód w drzewie to własny wyłącznik
      ..isoShared = false
      ..symbol = nextSymbol(p.circuits)
      ..board = current
      ..noLoop = false;
    unlinkRcd(c);
    if (device != null) linkRcd(c, device);
    widget.change(() => p.circuits.add(c));
    open(c.id);
  }

  void addDevice() {
    final chosen = byId(selected);
    final above = chosen != null && rcdOnly(chosen) && chosen.selective
        ? chosen
        : null;
    final c = Circuit(
      board: current,
      network: p.circuits.lastOrNull?.network ?? '',
      rcdMa: 30,
      rcdType: 'A',
      rcdFrom: above?.id ?? '',
      noLoop: true,
      isoShared: true,
    );
    widget.change(() => p.circuits.add(c));
    open(c.id);
  }

  Future<void> addBoard() async {
    final v = await askFields(context, 'Nowa rozdzielnica', {
      'Nazwa (np. RP1)': 'RP${boardsOf(p.circuits).length}',
    }, validate: (v) => v[0].trim().isEmpty ? 'Podaj nazwę.' : null);
    if (v == null || !mounted) return;
    setState(() {
      board = v[0].trim() == 'RG' ? '' : v[0].trim();
      selected = null;
      marked.clear();
    });
  }

  /// Zaznacza pozycję; na wąskim ekranie otwiera jej panel od dołu.
  void open(String id) {
    setState(() => selected = id);
    if (MediaQuery.sizeOf(context).width >= _sideFrom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || sheet != null) return;
      await showSheet<void>(
        context,
        (dialog) => StatefulBuilder(
          builder: (context, refresh) {
            sheet = refresh;
            final c = byId(selected);
            if (c == null) return const SizedBox.shrink();
            return panel(c, () => Navigator.pop(dialog));
          },
        ),
      );
      sheet = null;
    });
  }

  Widget panel(Circuit c, [VoidCallback? close]) {
    void leave(void Function(Circuit) run) {
      close?.call();
      run(c);
    }

    return DevicePanel(
      p,
      c,
      key: ValueKey(c.id),
      change: widget.change,
      typed: widget.typed,
      onMore: () => leave(widget.onMore),
      onDuplicate: () => leave(widget.onDuplicate),
      onRemove: () => leave(widget.onRemove),
      onClose: close,
    );
  }

  void assign(Circuit device) {
    widget.change(() {
      for (final c in p.circuits.toList()) {
        if (marked.contains(c.id)) placeUnder(p.circuits, c, device);
      }
    });
    setState(marked.clear);
  }

  static String _iso(Circuit c) {
    if (c.isoShared) return '—';
    final v = c.iso['L-PE'] ?? c.iso['L1-PE'] ?? c.iso['L-PEN'];
    return v ?? (c.riso != null ? formatNumber(c.riso) : '');
  }

  Widget mark(Circuit c) {
    final (icon, color) = switch (p.assessCircuit(c).verdict) {
      Verdict.ok => (Icons.check_circle, Colors.green),
      Verdict.fail => (Icons.cancel, Theme.of(context).colorScheme.error),
      Verdict.incomplete => (Icons.circle_outlined, Colors.grey),
    };
    return Tooltip(
      message: p.assessCircuit(c).verdict.label,
      child: Icon(icon, size: 16, color: color),
    );
  }

  /// Pozycja, którą można przeciągnąć na różnicówkę.
  Widget movable(Circuit c, Widget child) {
    final label = Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Text(c.name.isEmpty ? breakerLabel(c) : c.name),
      ),
    );
    // na telefonie zwykłe przeciągnięcie przewija listę
    return MediaQuery.sizeOf(context).width < 600
        ? LongPressDraggable<Circuit>(data: c, feedback: label, child: child)
        : Draggable<Circuit>(data: c, feedback: label, child: child);
  }

  Widget target(Circuit? device, Widget child) => DragTarget<Circuit>(
    onWillAcceptWithDetails: (d) => d.data.id != device?.id,
    onAcceptWithDetails: (d) =>
        widget.change(() => placeUnder(p.circuits, d.data, device)),
    builder: (_, over, _) =>
        Opacity(opacity: over.isEmpty ? 1 : .6, child: child),
  );

  Widget bar(Circuit c, int number) {
    final colors = Theme.of(context).colorScheme;
    final on = selected == c.id;
    final readings = [
      if (c.rcdTimeText.isNotEmpty) 't ${c.rcdTimeText} ms',
      if (c.rcdTrip != null) 'IΔ ${formatNumber(c.rcdTrip, 1)} mA',
    ].join(' · ');
    final about = [
      '${c.rcdMa} mA',
      if (c.rcdType.isNotEmpty) 'typ ${c.rcdType}',
      if (c.selective) 'selektywna S',
      if (c.name.isNotEmpty) c.name,
    ].join(' · ');
    return target(
      c,
      movable(
        c,
        Material(
          color: on ? colors.primary : colors.primaryContainer,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => open(c.id),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: on ? colors.onPrimary : colors.onPrimaryContainer,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(
                  children: [
                    Text(
                      'RCD$number',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(about, overflow: TextOverflow.ellipsis),
                    ),
                    Text(readings.isEmpty ? 'brak pomiaru' : readings),
                    const SizedBox(width: 10),
                    mark(c),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget cells(Widget zab, Widget name, List<Widget> values, bool wide) => Row(
    children: [
      SizedBox(width: 52, child: zab),
      Expanded(child: name),
      if (wide)
        for (final v in values) SizedBox(width: 70, child: v),
    ],
  );

  Widget line(Circuit c, {bool loose = false}) {
    final colors = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final sub = [
      if (c.testsRcd)
        '${c.rcbo ? 'RCBO' : 'RCD'} ${c.rcdMa} mA ${c.rcdType}'
      else if (c.hasRcd && loose)
        '${c.rcdMa} mA: nie wiadomo, za którą',
      if (c.room.isNotEmpty) c.room,
      if (!wide) ...[
        if (c.zs != null) 'Zs ${formatNumber(c.zs)}',
        if (_iso(c).isNotEmpty) 'Riso ${_iso(c)}',
        if (c.pe != null) 'PE ${formatNumber(c.pe)}',
      ],
    ].join(' · ');
    return movable(
      c,
      Material(
        color: selected == c.id
            ? colors.secondaryContainer
            : colors.surfaceContainerLow,
        child: InkWell(
          onTap: () => open(c.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
            child: Row(
              children: [
                if (loose)
                  Checkbox(
                    value: marked.contains(c.id),
                    visualDensity: VisualDensity.compact,
                    onChanged: (on) => setState(
                      () => on! ? marked.add(c.id) : marked.remove(c.id),
                    ),
                  ),
                Expanded(
                  child: cells(
                    Text(
                      breakerLabel(c),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name.isEmpty ? 'bez nazwy' : c.name),
                        if (sub.isNotEmpty) Text(sub, style: small),
                      ],
                    ),
                    [
                      Text(formatNumber(c.zs)),
                      Text(_iso(c)),
                      Text(formatNumber(c.pe)),
                    ],
                    wide,
                  ),
                ),
                mark(c),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget addHere(Circuit? device) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: () => addCircuit(device),
      icon: const Icon(Icons.add, size: 18),
      label: const Text('obwód tutaj'),
    ),
  );

  List<Widget> rows(RcdTree tree) {
    final numbers = rcdNumbers(p.circuits);
    final out = <Widget>[];
    final wide = MediaQuery.sizeOf(context).width >= 600;
    Widget indented(int depth, Widget child) => Padding(
      padding: EdgeInsets.only(left: depth * (wide ? 28.0 : 14.0)),
      child: child,
    );
    // przycisk „obwód tutaj” po ostatnim obwodzie różnicówki
    final open = <RcdRow>[];
    void finish(int depth) {
      while (open.isNotEmpty && open.last.depth >= depth) {
        final d = open.removeLast();
        out.add(indented(d.depth, addHere(d.c)));
      }
    }

    for (final r in tree.protected) {
      if (r.device) {
        finish(r.depth);
        out.add(
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: indented(r.depth, bar(r.c, numbers[r.c.id]!)),
          ),
        );
        open.add(r);
      } else {
        out.add(indented(r.depth, line(r.c)));
      }
    }
    finish(0);
    if (tree.open.isNotEmpty || tree.protected.isEmpty) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: target(
            null,
            Material(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: Row(
                  children: [
                    Text(
                      'Bez różnicówki',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    final assignable = tree.protected.any((r) => r.device);
    out
      ..addAll([for (final c in tree.open) line(c, loose: assignable)])
      ..add(addHere(null));
    return out;
  }

  Widget assignBar(RcdTree tree) {
    final numbers = rcdNumbers(p.circuits);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Zaznaczone: ${marked.length}. Przypisz:'),
            for (final r in tree.protected)
              if (r.device)
                FilledButton.tonal(
                  onPressed: () => assign(r.c),
                  child: Text('→ RCD${numbers[r.c.id]}'),
                ),
            TextButton(
              onPressed: () => setState(marked.clear),
              child: const Text('Anuluj'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final boards = {...boardsOf(p.circuits), current}.toList();
    final tree = rcdTree(p.circuits, current);
    marked.removeWhere((id) => !tree.open.any((c) => c.id == id));
    final chosen = byId(selected);
    final side = MediaQuery.sizeOf(context).width >= _sideFrom;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final missing = missingShared(p.circuits);
    final add = [
      FilledButton.icon(
        onPressed: () => addCircuit(
          chosen != null && rcdOnly(chosen) && chosen.board == current
              ? chosen
              : null,
        ),
        icon: const Icon(Icons.add),
        label: const Text('Obwód'),
      ),
      FilledButton.tonalIcon(
        onPressed: addDevice,
        icon: const Icon(Icons.add),
        label: const Text('Różnicówka'),
      ),
      if (wide)
        OutlinedButton.icon(
          onPressed: addBoard,
          icon: const Icon(Icons.add),
          label: const Text('Rozdzielnica'),
        ),
      // na telefonie dodawanie rozdzielnicy siedzi w tym samym przycisku
      if (boards.length > 1 || !wide)
        PopupMenuButton<String>(
          tooltip: 'Rozdzielnica',
          onSelected: (b) => b == _newBoard
              ? addBoard()
              : setState(() {
                  board = b;
                  selected = null;
                  marked.clear();
                }),
          itemBuilder: (_) => [
            for (final b in boards)
              PopupMenuItem(value: b, child: Text(boardName(b))),
            const PopupMenuItem(
              value: _newBoard,
              child: Text('+ Nowa rozdzielnica'),
            ),
          ],
          child: Chip(label: Text('${boardName(current)} ▾')),
        ),
    ];
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
      children: [
        ...widget.header(add),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Punkty: ${p.circuits.length}. Ocena: ${p.verdict.label}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (missing.isNotEmpty)
          Text(
            missing.join('. '),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (wide)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 40, 0),
            child: DefaultTextStyle.merge(
              style: Theme.of(context).textTheme.labelSmall,
              child: cells(const Text('Zab.'), const Text('Obwód'), const [
                Text('Zs [Ω]'),
                Text('L-PE [MΩ]'),
                Text('PE [Ω]'),
              ], true),
            ),
          ),
        ...rows(tree),
      ],
    );
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: list),
              if (side && chosen != null && chosen.board == current) ...[
                const VerticalDivider(width: 1),
                SizedBox(width: 360, child: panel(chosen)),
              ],
            ],
          ),
        ),
        if (marked.isNotEmpty) assignBar(tree),
      ],
    );
  }
}
