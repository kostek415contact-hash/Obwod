part of 'measurements.dart';

extension _Toolbar on _MeasurementsState {
  /// Układ sieci dla całego protokołu; pojedynczy punkt ma go w panelu.
  void setNetwork(String n) => widget.change(() {
    widget.p.network = n;
    for (final c in widget.p.circuits) {
      c.network = n;
    }
  });

  Widget networkButton() {
    final p = widget.p;
    final used = {for (final c in p.circuits) p.networkOf(c)};
    final label = used.length > 1 ? 'mieszany' : used.firstOrNull ?? p.network;
    return PopupMenuButton<String>(
      tooltip: 'Układ sieci dla wszystkich punktów',
      onSelected: setNetwork,
      itemBuilder: (_) => [
        for (final n in networks) PopupMenuItem(value: n, child: Text(n)),
      ],
      child: Chip(
        avatar: const Icon(Icons.hub_outlined, size: 18),
        label: Text('Układ: $label'),
      ),
    );
  }

  Future<void> setBuilding() async {
    final points = widget.p.circuits;
    final v = await askFields(
      context,
      'Budynek dla punktów (${points.length})',
      {'Budynek (puste: jeden)': points.firstOrNull?.building ?? ''},
    );
    if (v == null || !mounted) return;
    widget.change(() {
      for (final c in points) {
        c.building = v[0].trim();
      }
    });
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

  /// Pasek nad drzewem: dodawanie i wczytywanie.
  Widget treeBar(List<Widget> add) {
    final screen = MediaQuery.sizeOf(context);
    final narrow = screen.width < 600;
    final roomy = screen.width >= 1500;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ...add,
          if (narrow)
            IconButton.filledTonal(
              tooltip: 'Szybkie wpisywanie',
              onPressed: () => widget.onQuick(Test.loop),
              icon: const Icon(Icons.bolt),
            )
          else
            FilledButton.tonalIcon(
              onPressed: () => widget.onQuick(Test.loop),
              icon: const Icon(Icons.bolt),
              label: const Text('Szybkie wpisywanie'),
            ),
          loadMenu(),
          if (roomy) networkButton(),
          if (!narrow && screen.height >= 600)
            IconButton.outlined(
              tooltip: 'Cofnij (Ctrl+Z)',
              onPressed: widget.onUndo,
              icon: const Icon(Icons.undo),
            ),
          more(!roomy),
        ],
      ),
    );
  }

  /// Rzadsze działania.
  Widget more(bool networksHere) {
    PopupMenuItem<VoidCallback> item(String label, VoidCallback action) =>
        PopupMenuItem(value: action, child: Text(label));
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Więcej działań',
      icon: const Icon(Icons.more_horiz),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        item('Kilka punktów naraz', () => widget.onAdd('', '')),
        item('Seria', () => widget.onSeries('', '')),
        const PopupMenuDivider(),
        if (networksHere)
          for (final n in networks)
            item('Układ sieci: $n', () => setNetwork(n)),
        item('Dopuszczalne R PE', askLimit),
        item('Budynek', setBuilding),
        item('Zapisz jako zestaw', widget.saveSet),
      ],
    );
  }
}
