import 'package:flutter/material.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/breakers.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';
import 'package:obwod/modules/protocols/data/tree.dart';
import 'package:obwod/modules/protocols/ui/device_panel.dart';
import 'package:obwod/modules/protocols/ui/point_entry.dart';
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

  /// W panelu cały obwód, a nie jeden punkt.
  bool whole = false;

  /// Zwinięte obwody i ten, pod którym otwarty jest wiersz nowego punktu.
  final folded = <String>{};
  String? adding;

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
  void open(String id, {bool breaker = false}) {
    setState(() {
      selected = id;
      whole = breaker;
    });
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

    final points = pointsOf(p.circuits, c);
    final kind = points.length < 2 && !isoOnly(c)
        ? PanelKind.single
        : whole
        ? PanelKind.breaker
        : PanelKind.point;
    return DevicePanel(
      p,
      c,
      key: ValueKey((c.id, kind)),
      kind: kind,
      onAddPoint: rcdOnly(c) || kind == PanelKind.point
          ? null
          : () {
              close?.call();
              setState(() {
                adding = c.id;
                folded.remove(breakerKey(p.circuits, c));
              });
            },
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
        if (marked.contains(c.id)) place(c, device);
      }
    });
    setState(marked.clear);
  }

  /// Przestawia cały obwód, w którym jest [c].
  void place(Circuit c, Circuit? device) {
    final points = pointsOf(p.circuits, c);
    final rcbo = rcboOf(points);
    if (rcdOnly(c) || points.length < 2) {
      placeUnder(p.circuits, c, device);
    } else if (rcbo != null) {
      // punkty za RCBO idą razem z nim
      placeUnder(p.circuits, rcbo, device);
      for (final o in points) {
        o.board = rcbo.board;
      }
    } else {
      for (final o in points) {
        placeUnder(p.circuits, o, device);
      }
    }
  }

  void join() {
    final chosen = [
      for (final c in p.circuits)
        if (marked.contains(c.id)) c,
    ];
    // obwodem zostaje pomiar izolacji, jeśli jest wśród zaznaczonych
    final target = chosen.where(isoOnly).firstOrNull ?? chosen.first;
    widget.change(
      () => joinBreaker(p.circuits, [
        for (final c in chosen)
          if (c != target) c,
      ], target),
    );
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
    onAcceptWithDetails: (d) => widget.change(() => place(d.data, device)),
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

  Widget line(
    Circuit c, {
    bool loose = false,
    bool inside = false,
    bool own = true,
  }) {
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
        if (own && _iso(c).isNotEmpty) 'Riso ${_iso(c)}',
        if (c.pe != null) 'PE ${formatNumber(c.pe)}',
      ],
    ].join(' · ');
    return movable(
      c,
      Material(
        color: selected == c.id && !(inside && whole)
            ? colors.secondaryContainer
            : colors.surfaceContainerLow,
        child: InkWell(
          onTap: () => open(c.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
            child: Row(
              children: [
                if (inside)
                  const SizedBox(width: 24)
                else if (loose)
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
                      inside ? '' : breakerLabel(c),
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
                      Text(own ? _iso(c) : ''),
                      Text(formatNumber(c.pe)),
                    ],
                    wide,
                  ),
                ),
                mark(c),
                if (!inside && !rcdOnly(c))
                  IconButton(
                    tooltip: 'Punkt w tym obwodzie',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add, size: 18),
                    onPressed: () => setState(() => adding = c.id),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Nagłówek obwodu z wieloma punktami: zabezpieczenie i izolacja raz.
  Widget head(List<Circuit> points, {bool loose = false}) {
    final colors = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final key = breakerKey(p.circuits, points.first);
    final holder = isolationOf(points);
    final rcbo = rcboOf(points);
    final main = rcbo ?? holder;
    final verdicts = {for (final c in points) p.assessCircuit(c).verdict};
    final (icon, color) = verdicts.contains(Verdict.fail)
        ? (Icons.cancel, colors.error)
        : verdicts.contains(Verdict.incomplete)
        ? (Icons.circle_outlined, Colors.grey)
        : (Icons.check_circle, Colors.green);
    final iso = holder.isoShared ? '' : _iso(holder);
    final count = points.where((c) => !isoOnly(c)).length;
    final sub = [
      count == 0 ? 'przeciągnij tu punkty' : 'punktów: $count',
      if (rcbo != null) 'RCBO ${rcbo.rcdMa} mA ${rcbo.rcdType}',
      if (!wide) iso.isEmpty ? 'brak izolacji' : 'Riso $iso',
    ].join(' · ');
    final all = points.every((c) => marked.contains(c.id));
    return DragTarget<Circuit>(
      onWillAcceptWithDetails: (d) =>
          !rcdOnly(d.data) && !points.contains(d.data),
      onAcceptWithDetails: (d) => widget.change(
        () =>
            joinBreaker(p.circuits, pointsOf(p.circuits, d.data), points.first),
      ),
      builder: (_, over, _) => movable(
        main,
        Material(
          color: selected == main.id && whole || over.isNotEmpty
              ? colors.secondaryContainer
              : colors.surfaceContainerHigh,
          child: InkWell(
            onTap: () => open(main.id, breaker: true),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
              child: Row(
                children: [
                  if (loose)
                    Checkbox(
                      value: all,
                      visualDensity: VisualDensity.compact,
                      onChanged: (on) => setState(() {
                        for (final c in points) {
                          on! ? marked.add(c.id) : marked.remove(c.id);
                        }
                      }),
                    ),
                  Expanded(
                    child: cells(
                      Text(
                        breakerLabel(points.first),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            breakerTitle(points),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(sub, style: small),
                        ],
                      ),
                      [
                        const Text(''),
                        Text(iso.isEmpty ? 'brak' : iso),
                        const Text(''),
                      ],
                      wide,
                    ),
                  ),
                  Icon(icon, size: 16, color: color),
                  IconButton(
                    tooltip: folded.contains(key) ? 'Rozwiń' : 'Zwiń',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      folded.contains(key)
                          ? Icons.expand_more
                          : Icons.expand_less,
                      size: 18,
                    ),
                    onPressed: () => setState(
                      () => folded.contains(key)
                          ? folded.remove(key)
                          : folded.add(key),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Obwód: jeden wiersz, gdy ma jeden punkt, inaczej nagłówek z punktami.
  List<Widget> breaker(List<Circuit> points, {bool loose = false}) {
    final key = breakerKey(p.circuits, points.first);
    final entry = points.any((c) => c.id == adding)
        ? PointEntry(
            key: ValueKey(('nowy', adding)),
            hint: followingName(p.circuits, points.last.name),
            add: (name, zs, pe) => widget.change(
              () => addPoint(
                p.circuits,
                points.first,
                name: name,
                zs: zs,
                pe: pe,
              ),
            ),
            close: () => setState(() => adding = null),
          )
        : null;
    final holder = isolationOf(points);
    if (points.length < 2 && !isoOnly(points.single)) {
      return [line(points.single, loose: loose), ?entry];
    }
    return [
      head(points, loose: loose),
      if (!folded.contains(key)) ...[
        // izolacja obwodu jest w nagłówku; każda dodatkowa ma swój wiersz
        for (final c in points)
          if (!(c == holder && isoOnly(c)))
            line(c, inside: true, own: c != holder),
        entry ??
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 60),
                child: TextButton.icon(
                  onPressed: () => setState(() => adding = points.first.id),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('punkt'),
                ),
              ),
            ),
      ],
    ];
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

    final done = <String>{};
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
      } else if (done.add(breakerKey(p.circuits, r.c))) {
        final points = pointsOf(p.circuits, r.c);
        for (final w in breaker(points)) {
          out.add(indented(r.depth, w));
        }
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
    for (final c in tree.open) {
      if (done.add(breakerKey(p.circuits, c))) {
        out.addAll(breaker(pointsOf(p.circuits, c), loose: true));
      }
    }
    out.add(addHere(null));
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
            if (marked.length > 1)
              FilledButton(onPressed: join, child: const Text('Jeden obwód')),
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
