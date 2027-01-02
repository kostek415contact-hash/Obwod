part of 'measurements.dart';

extension _Selection on _MeasurementsState {
  /// Zmiana z przyciskiem „Cofnij” w komunikacie.
  void offerUndo(String done, String before) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(done),
          persist: false,
          action: SnackBarAction(
            label: 'Cofnij',
            onPressed: () => restore(before),
          ),
        ),
      );
  }

  String snapshot() => jsonEncode({
    'circuits': [for (final c in widget.p.circuits) c.toJson()],
    'forms': widget.p.forms,
  });

  void restore(String before) {
    final was = jsonDecode(before) as Map<String, dynamic>;
    widget.change(() {
      widget.p.circuits
        ..clear()
        ..addAll([
          for (final c in was['circuits'] as List)
            Circuit.fromJson(c as Map<String, dynamic>),
        ]);
      widget.p.forms
        ..clear()
        ..addAll((was['forms'] as Map).cast<String, String>());
    });
  }

  Future<void> merge(List<Circuit> points) async {
    final before = snapshot();
    final done = await mergePoints(context, widget.p, widget.change, points);
    if (!done || !mounted) return;
    offerUndo('Połączono punkty', before);
  }

  /// Fazy jednego obwodu w osobnych punktach: połączenie jednym przyciskiem.
  Widget suggestion() {
    final group = phaseGroups(widget.p.circuits)
        .where((g) => !dismissed.contains(g.last.id))
        .firstOrNull;
    if (group == null) return const SizedBox.shrink();
    final name = group.last.name.replaceFirst(RegExp(r' \(L[123]\)'), '');
    return Card(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '„$name” ma fazy w osobnych punktach. Połączyć w jeden?',
              ),
            ),
            FilledButton.tonal(
              onPressed: () => merge(group),
              child: const Text('Połącz w jeden'),
            ),
            IconButton(
              tooltip: 'Nie teraz',
              onPressed: () => update(() => dismissed.add(group.last.id)),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}
