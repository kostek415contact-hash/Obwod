part of 'measurements.dart';

extension _Toolbar on _MeasurementsState {
  /// Układ sieci dla widocznych punktów: cały protokół, piętro albo
  /// pomieszczenie wybrane w drzewie.
  Widget networkButton() {
    final p = widget.p;
    final shown = [
      for (final c in p.circuits)
        if ((floor == null || c.level == floor) &&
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
        // na wąskim ekranie ikona zastępuje słowo, żeby pasek się zmieścił
        label: Text(
          MediaQuery.sizeOf(context).width < 600 ? label : 'Układ: $label',
        ),
      ),
    );
  }

  /// Przypisuje budynek punktom widocznym w wybranej gałęzi drzewa.
  Future<void> setBuilding() async {
    final shown = [
      for (final c in widget.p.circuits)
        if ((floor == null || c.level == floor) &&
            (room == null || c.room == room))
          c,
    ];
    final v = await askFields(
      context,
      'Budynek dla punktów (${shown.length})',
      {'Budynek (puste: jeden)': shown.firstOrNull?.building ?? ''},
    );
    if (v == null || !mounted) return;
    floor = room = null;
    widget.change(() {
      for (final c in shown) {
        c.building = v[0].trim();
      }
    });
  }

  Widget markBar() {
    final chosen = marked;
    if (chosen == null) return const SizedBox.shrink();
    final picked = [
      for (final c in widget.p.ordered)
        if (chosen.contains(c.id)) c,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('Zaznacz punkty, które są jednym (${picked.length})'),
          FilledButton.icon(
            onPressed: picked.length < 2
                ? null
                : () async {
                    final done = await mergePoints(
                      context,
                      widget.p,
                      widget.change,
                      picked,
                    );
                    if (done && mounted) update(() => marked = null);
                  },
            icon: const Icon(Icons.merge),
            label: const Text('Połącz'),
          ),
          TextButton(
            onPressed: () => update(() => marked = null),
            child: const Text('Anuluj'),
          ),
        ],
      ),
    );
  }

  /// Wszystkie sposoby wczytania punktów w jednym menu.
  Widget loadMenu() => PopupMenuButton<VoidCallback>(
    tooltip: 'Wczytaj punkty',
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(value: widget.onDescribe, child: const Text('Z opisu')),
      for (final (_, label, action) in widget.imports)
        PopupMenuItem(value: action, child: Text(label)),
    ],
    child: const Chip(
      avatar: Icon(Icons.download_outlined, size: 18),
      label: Text('Wczytaj'),
    ),
  );

  Future<void> askLimit() async {
    final p = widget.p;
    final v = await askFields(context, 'Dopuszczalne R PE', {
      'Ω (puste: bez oceny)': p.forms['limit.pe'] ?? '',
    });
    if (v == null || !mounted) return;
    widget.change(() {
      final value = v[0].trim();
      value.isEmpty ? p.forms.remove('limit.pe') : p.forms['limit.pe'] = value;
    });
  }

  /// Pod arkuszem: ile punktów w jakim stanie i skróty.
  Widget footer(List<CircuitGroup> visible) {
    var good = 0, bad = 0, open = 0;
    for (final g in visible) {
      for (final c in g.circuits) {
        switch (widget.p.assessCircuit(c).verdict) {
          case Verdict.ok:
            good++;
          case Verdict.fail:
            bad++;
          case Verdict.incomplete:
            open++;
        }
      }
    }
    final style = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        children: [
          Text(
            'Punktów ${good + bad + open} · dobrych $good · złych $bad · '
            'bez pomiaru $open',
            style: style,
          ),
          Text(
            'Enter: w dół · Tab: w prawo · Ctrl+D: powiel · Ctrl+Z: cofnij',
            style: style,
          ),
        ],
      ),
    );
  }

  /// Jeden wiersz z tym, czego używa się stale; reszta w menu.
  Widget toolbar({required bool wide}) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!wide) chips(),
        if (wide)
          FilledButton.icon(
            onPressed: () => widget.onAdd(floor ?? '', room ?? ''),
            icon: const Icon(Icons.add),
            label: const Text('Punkt'),
          ),
        FilledButton.tonalIcon(
          onPressed: () => widget.onQuick(test),
          icon: const Icon(Icons.bolt),
          label: const Text('Szybkie wpisywanie'),
        ),
        loadMenu(),
        networkButton(),
        if (wide) sheetSwitch(),
        more(wide: wide),
      ],
    ),
  );

  /// Rzadsze działania; te dla punktu dotyczą wiersza z kursorem.
  Widget more({required bool wide}) {
    final c = current;
    PopupMenuItem<VoidCallback> item(String label, VoidCallback? action) =>
        PopupMenuItem(
          value: action,
          enabled: action != null,
          child: Text(label),
        );
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Więcej działań',
      icon: const Icon(Icons.more_horiz),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        item('Seria', () => widget.onSeries(floor ?? '', room ?? '')),
        if (widget.p.circuits.length > 1)
          item('Łącz punkty', () => update(() => marked = {})),
        if (wide) ...[
          const PopupMenuDivider(),
          item('Powiel', c == null ? null : () => widget.onDuplicate(c)),
          item(
            'Wypełnij w dół',
            c == null || below(c).isEmpty ? null : () => fillDown(c),
          ),
          item('Uwaga', c == null ? null : () => note(c)),
        ],
        const PopupMenuDivider(),
        item('Dopuszczalne R PE', askLimit),
        item('Budynek', setBuilding),
        if (widget.p.circuits.isNotEmpty)
          item('Zapisz jako zestaw', widget.saveSet),
      ],
    );
  }
}
