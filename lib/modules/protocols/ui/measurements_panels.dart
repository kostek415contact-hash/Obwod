part of 'measurements.dart';

extension _Panels on _MeasurementsState {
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

  /// Podpowiedź o nietypowym wyniku: zaznaczony punkt albo pierwszy taki.
  Widget? odd(List<CircuitGroup> visible, Map<String, int> numbers) {
    final points = [?current, for (final g in visible) ...g.circuits];
    for (final c in points) {
      final found = unusualOf(widget.p, c, older).firstOrNull;
      if (found == null) continue;
      final (reading, why) = found;
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Row(
          children: [
            Icon(Icons.warning_amber, color: Colors.amber.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Punkt ${numbers[c.id]} ${c.name}, wynik nietypowy. $why',
              ),
            ),
            TextButton(
              onPressed: () =>
                  widget.change(() => keepReading(widget.p, c, reading)),
              child: const Text('Zostaw, zmierzyłem tak'),
            ),
          ],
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
            PhotoThumbnail(widget.app, ph, onClosed: () => update(() {})),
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
}
