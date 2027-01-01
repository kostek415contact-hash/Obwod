part of 'measurements.dart';

/// Dopisywanie i zmiany wprost w tabeli.
extension _Inline on _MeasurementsState {
  /// Pole nowego punktu stoi pod wybranym pomieszczeniem, a bez wyboru pod
  /// ostatnim. Nie chodzi za kursorem, żeby wiersze nie skakały.
  bool isTarget(CircuitGroup g, List<CircuitGroup> visible) {
    final wanted = visible.any((v) => (v.floor, v.room) == addAt)
        ? addAt
        : visible.isEmpty
        ? null
        : (visible.last.floor, visible.last.room);
    return (g.floor, g.room) == wanted;
  }

  Widget newPoint(CircuitGroup g, {bool wide = true}) => NewPointField(
    key: const ValueKey('nowy-punkt'),
    p: widget.p,
    level: g.floor,
    room: g.room,
    name: newName,
    focus: newFocus,
    wide: wide,
    onAdd: (c) => widget.change(() => widget.p.circuits.add(c)),
  );

  void addHere(CircuitGroup g) {
    update(() => addAt = (g.floor, g.room));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => newFocus.requestFocus(),
    );
  }

  Future<void> movePoints(List<Circuit> points, String title) async {
    final v = await askFields(context, title, {
      'Piętro / część budynku': points.first.floor,
      'Pomieszczenie': points.first.room,
    });
    if (v == null || !mounted) return;
    addAt = null;
    apply(
      'Przeniesiono punkty',
      () => setPlace(points, v[0].trim(), v[1].trim()),
    );
  }

  Future<void> renamePlace(CircuitGroup g) =>
      movePoints([...g.circuits], 'Nazwa pomieszczenia');

  List<(String, VoidCallback?)> rowMenu(Circuit c) {
    final here = [
      for (final o in widget.p.circuits)
        if (o.level == c.level && o.room == c.room) o,
    ];
    final i = here.indexOf(c);
    return [
      ('Wszystkie pola', () => widget.onEdit(c)),
      ('Powiel bez wyników', () => widget.onDuplicate(c)),
      ('Przenieś do pomieszczenia…', () => movePoints([c], 'Przenieś punkt')),
      ('Połącz z wierszem wyżej', i > 0 ? () => merge([here[i - 1], c]) : null),
      ('Wypełnij w dół', below(c).isEmpty ? null : () => fillDown(c)),
      ('Uwaga', () => note(c)),
      ('Usuń punkt', () => widget.onRemove(c)),
    ];
  }

  /// Pusty protokół: trzy sposoby na początek.
  Widget emptyState() {
    final theme = Theme.of(context);
    Widget tile(IconData icon, String title, String sub, VoidCallback? on) =>
        SizedBox(
          width: 230,
          height: 116,
          child: FilledButton.tonal(
            onPressed: on,
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon),
                const SizedBox(height: 6),
                Text(title, textAlign: TextAlign.center),
                Text(
                  sub,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
    final old = widget.imports.where((i) => i.$1 == Icons.history).firstOrNull;
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Nie ma jeszcze punktów', style: theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                tile(
                  Icons.add,
                  'Dodaj punkty',
                  'kilka naraz',
                  () => widget.onAdd(floor ?? '', room ?? ''),
                ),
                Builder(
                  builder: (context) => tile(
                    Icons.download_outlined,
                    'Wczytaj punkty',
                    'z miernika, pliku albo opisu',
                    () => loadAt(boxOf(context)!),
                  ),
                ),
                if (old != null)
                  tile(old.$1, old.$2, 'punkty bez wyników', old.$3),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> loadAt(Rect at) async {
    final screen = MediaQuery.sizeOf(context);
    final picked = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(
        at.left,
        at.bottom,
        screen.width - at.right,
        0,
      ),
      items: [
        PopupMenuItem(value: widget.onDescribe, child: const Text('Z opisu')),
        for (final (_, label, action) in widget.imports)
          PopupMenuItem(value: action, child: Text(label)),
      ],
    );
    picked?.call();
  }
}
