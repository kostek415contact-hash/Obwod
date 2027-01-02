part of 'rcd_tree_view.dart';

/// Narzędzia nad drzewem i działania na zaznaczonych obwodach.
extension _Tools on _RcdTreeViewState {
  bool _lacks(Circuit c) => p.assessCircuit(c).verdict == Verdict.incomplete;

  bool _grouped(List<Circuit> points) =>
      points.length > 1 || isoOnly(points.first);

  /// Miejsca z brakami w obwodzie, od góry: nagłówek, potem punkty.
  List<(Circuit, bool)> _gapsIn(List<Circuit> points) {
    if (!_grouped(points)) {
      return [if (_lacks(points.first)) (points.first, false)];
    }
    final holder = isolationOf(points);
    final main = rcboOf(points) ?? holder;
    final own = Circuit.fromJson(holder.toJson())..isoShared = true;
    return [
      // wspólna izolacja brakuje w nagłówku, reszta przy punktach
      if (p.assessCircuit(holder).insulation == Verdict.incomplete)
        (main, true),
      for (final c in points)
        if (!(c == holder && isoOnly(c)) && _lacks(c == holder ? own : c))
          (c, false),
    ];
  }

  /// Obwody i różnicówki z brakami w kolejności wierszy.
  List<(Circuit, bool)> gapList(RcdTree tree) {
    final done = <String>{};
    return [
      for (final r in tree.protected)
        if (r.device) ...[
          if (_lacks(r.c)) (r.c, false),
        ] else if (done.add(breakerKey(p.circuits, r.c)))
          ..._gapsIn(pointsOf(p.circuits, r.c)),
      for (final c in tree.open)
        if (done.add(breakerKey(p.circuits, c)))
          ..._gapsIn(pointsOf(p.circuits, c)),
    ];
  }

  /// Czy obwód zostaje na liście przy „Tylko braki”. Zaznaczony zostaje też
  /// po uzupełnieniu, żeby nie znikał w trakcie pisania.
  bool _shows(List<Circuit> points) =>
      !onlyGaps ||
      points.any(
        (c) => c.id == selected || c.id == adding || c.id == editing,
      ) ||
      _gapsIn(points).isNotEmpty;

  void nextGap(List<(Circuit, bool)> gaps, RcdTree tree) {
    if (gaps.isEmpty) return;
    final order = [for (final c in p.ordered) c.id];
    var at = gaps.indexWhere((g) => g.$1.id == selected && g.$2 == whole);
    // bieżące miejsce już uzupełnione: pierwsze dalej na liście
    if (at < 0 && selected != null) {
      final here = order.indexOf(selected!);
      at = gaps.indexWhere((g) => order.indexOf(g.$1.id) > here) - 1;
      if (at < -1) at = -1;
    }
    final (c, breaker) = gaps[(at + 1) % gaps.length];
    update(() => unfold(c));
    open(c.id, breaker: breaker);
    _reveal(c.id);
  }

  Widget gapBar(RcdTree tree, Widget counts) {
    final gaps = gapList(tree);
    final groups = {
      for (final c in p.circuits)
        if (c.board == current)
          if (rcdOnly(c))
            _RcdTreeViewState._rcdKey(c)
          else if (_grouped(pointsOf(p.circuits, c)))
            breakerKey(p.circuits, c),
    };
    final allFolded = groups.isNotEmpty && folded.containsAll(groups);
    // na telefonie same ikony: wszystko w jednym wierszu, więcej miejsca na listę
    final narrow = MediaQuery.sizeOf(context).width < 600;
    Widget action(IconData icon, String label, VoidCallback? on) => narrow
        ? IconButton(onPressed: on, tooltip: label, icon: Icon(icon))
        : TextButton.icon(
            onPressed: on,
            icon: Icon(icon, size: 18),
            label: Text(label),
          );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilterChip(
            label: Text('Tylko braki (${gaps.length})'),
            selected: onlyGaps,
            onSelected: (v) => update(() => onlyGaps = v),
          ),
          action(
            Icons.skip_next,
            'Następny brak',
            gaps.isEmpty ? null : () => nextGap(gaps, tree),
          ),
          if (groups.isNotEmpty)
            action(
              allFolded ? Icons.unfold_more : Icons.unfold_less,
              allFolded ? 'Rozwiń wszystko' : 'Zwiń wszystko',
              () => update(
                () => allFolded ? folded.clear() : folded.addAll(groups),
              ),
            ),
          if (unlinked(p.circuits) case final u
              when u.isolations.isNotEmpty && u.points.isNotEmpty)
            ActionChip(
              avatar: const Icon(Icons.link, size: 18),
              label: Text('Połącz izolacje (${u.isolations.length})'),
              onPressed: () => link(u),
            ),
          Padding(padding: const EdgeInsets.only(left: 6), child: counts),
        ],
      ),
    );
  }

  Future<void> link(Unlinked u) async {
    final pairs = await askLinks(context, u);
    if (pairs == null || !mounted) return;
    undoable(
      'Połączono izolacje z punktami: ${pairs.length}.',
      () => linkIsolations(p.circuits, pairs),
    );
    update(() => selected = null);
  }

  /// Punkty zaznaczonych obwodów, razem z pozostałymi z tych obwodów.
  List<Circuit> get markedPoints => {
    for (final c in p.circuits)
      if (marked.contains(c.id)) ...pointsOf(p.circuits, c),
  }.toList();

  /// Zabezpieczenie, producent i model dla wielu obwodów naraz.
  Future<void> protect() async {
    final points = markedPoints;
    final chosen = await askProtection(context, [
      for (final o in widget.protocols) ...o.circuits,
      ...p.circuits,
    ], circuits: {for (final c in points) breakerKey(p.circuits, c)}.length);
    if (chosen == null || !mounted) return;
    undoable(
      'Ustawiono w zaznaczonych.',
      () => setBreakers(
        points,
        type: chosen.type,
        amps: chosen.amps,
        maker: chosen.maker,
        model: chosen.model,
      ),
    );
    update(marked.clear);
  }

  Future<void> moveMarked() async {
    final points = markedPoints;
    final v = await askFields(
      context,
      'Pomieszczenie dla punktów (${points.length})',
      {
        'Piętro / część budynku': points.first.floor,
        'Pomieszczenie': points.first.room,
      },
    );
    if (v == null || !mounted) return;
    undoable(
      'Przeniesiono punkty.',
      () => setPlace(points, v[0].trim(), v[1].trim()),
    );
    update(marked.clear);
  }

  Future<void> removeMarked() async {
    final points = markedPoints;
    if (!await confirm(context, 'Usunąć punkty (${points.length})?')) return;
    if (!mounted) return;
    undoable('Usunięto punkty.', () => removePoints(p, points));
    update(() {
      marked.clear();
      selected = null;
    });
  }

  Widget assignBar(RcdTree tree) {
    final numbers = rcdNumbers(p.circuits);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Zaznaczone: ${marked.length}.'),
            FilledButton.tonalIcon(
              onPressed: protect,
              icon: const Icon(Icons.electric_bolt, size: 18),
              label: const Text('Zabezpieczenie i producent'),
            ),
            if (marked.length > 1)
              FilledButton(onPressed: join, child: const Text('Jeden obwód')),
            for (final r in tree.protected)
              if (r.device)
                FilledButton.tonal(
                  onPressed: () => assign(r.c),
                  child: Text('→ RCD${numbers[r.c.id]}'),
                ),
            OutlinedButton(
              onPressed: moveMarked,
              child: const Text('Pomieszczenie'),
            ),
            OutlinedButton(
              onPressed: removeMarked,
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('Usuń'),
            ),
            IconButton(
              tooltip: 'Anuluj zaznaczenie',
              onPressed: () => update(marked.clear),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}
