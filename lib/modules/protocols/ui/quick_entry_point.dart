part of 'quick_entry.dart';

/// Bieżący punkt szybkiego wpisywania, ostrzeżenie i lista punktów.
extension _Point on _QuickEntryState {
  Widget testChips() => Wrap(
    spacing: 6,
    children: [
      for (final t in Test.values)
        ChoiceChip(
          label: Text('${t.label} (${QuickEntry.waiting(widget.p, t).length})'),
          selected: test == t,
          onSelected: (_) => switchTo(t),
        ),
    ],
  );
  Widget warning(String text) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Pulse(color: Colors.amber.shade700, child: warningBox(text)),
  );

  Widget warningBox(String text) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border.all(color: Colors.amber.shade700, width: 2),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(Icons.warning_amber, color: Colors.amber.shade700),
        const SizedBox(width: 10),
        Expanded(child: Text('Wynik nietypowy. $text')),
        Column(
          children: [
            TextButton(
              onPressed: () {
                clearValue();
                write();
              },
              child: const Text('Popraw'),
            ),
            TextButton(
              onPressed: () {
                if (typedPoint() case final c?) {
                  keepReading(widget.p, c, switch (test) {
                    Test.rcd => Reading.rcd,
                    Test.insulation => Reading.insulation,
                    _ => Reading.loop,
                  });
                  enter();
                }
              },
              child: const Text('Zostaw'),
            ),
          ],
        ),
      ],
    ),
  );

  /// Pola i podpowiedzi dla bieżącego punktu.
  Widget pointForm() {
    final done = at >= points.length;
    final theme = Theme.of(context);
    if (done) {
      return Column(
        children: [
          testChips(),
          const SizedBox(height: 16),
          const Text('Nie ma więcej punktów do uzupełnienia.'),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Wróć do protokołu'),
          ),
          if (QuickEntry.all(widget.p, test).isNotEmpty)
            TextButton(
              onPressed: review,
              child: const Text('Przejdź po wszystkich, żeby poprawić'),
            ),
        ],
      );
    }
    final c = current;
    final preview = typedPoint();
    final why = preview == null ? <String>[] : explain(widget.p, preview);
    final limit = widget.p.assessCircuit(c).zsMax;
    final was = previousPoint(widget.p, c, older);
    final odd = switch (test) {
      _ when preview == null => null,
      Test.loop => unusualZs(widget.p, preview, previous: was?.zs),
      Test.rcd => unusualRcd(
        widget.p,
        preview,
        previous: previousPoint(widget.p, c, older, Reading.rcd),
      ),
      Test.insulation => unusualIso(
        widget.p,
        preview,
        previous: previousPoint(widget.p, c, older, Reading.insulation),
      ),
      Test.continuity => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!short) ...[testChips(), const SizedBox(height: 8)],
        GrowingBar(
          at / points.length,
          from: at == 0 ? 0 : (at - 1) / points.length,
        ),
        const SizedBox(height: 8),
        Text(
          '${at + 1} z ${points.length}   ${placeName(c.level, c.room)}',
          style: theme.textTheme.bodySmall,
        ),
        Text(
          titleOf(c),
          style: short
              ? theme.textTheme.titleMedium
              : theme.textTheme.headlineSmall,
        ),
        Text(switch (test) {
          Test.loop =>
            'Zabezpieczenie '
                '${protectionLabel(c.type, formatNumber(c.amps ?? c.ia))}',
          Test.rcd => 'RCD ${c.rcdMa} mA typ ${c.rcdType}',
          Test.insulation => [
            'Próba ${c.testVoltage} V',
            if (c.iso.isNotEmpty)
              'wpisane: '
                  '${c.iso.entries.map((e) => '${e.key} ${e.value}').join(', ')}',
          ].join(' · '),
          Test.continuity => 'Ciągłość przewodu ochronnego',
        }),
        SizedBox(height: short ? 8 : 12),
        field(value, switch (test) {
          Test.loop => 'Zs [Ω]',
          Test.rcd => 'Czas zadziałania [ms]',
          Test.insulation =>
            missing(c).isEmpty || missing(c).length == pairs(c).length
                ? 'Wszystkie pary [MΩ], np. >999'
                : '${missing(c).join(', ')} [MΩ], np. >999',
          Test.continuity => 'R PE [Ω]',
        }, first: true),
        // wstawia tylko do pola; zapis dopiero po „Dalej”
        if (test == Test.insulation)
          QuickPicks(const ['>999', '>500', '>200', '>'], (v) {
            putValue(v);
            write();
          }, label: 'Odczyt'),
        if (test == Test.rcd) ...[
          const SizedBox(height: 10),
          field(second, 'Prąd zadziałania [mA]'),
          const SizedBox(height: 10),
          field(third, 'Czas przy 5×IΔn [ms], nieobowiązkowo'),
        ],
        const SizedBox(height: 8),
        if (test == Test.loop && preview?.zs != null && limit != null)
          gauge(preview!.zs!, limit)
        else if (test == Test.loop && limit != null)
          Text('Dopuszczalnie ${formatNumber(limit, 3)} Ω'),
        if (why.isNotEmpty)
          Text(
            why.join('; '),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (test == Test.loop && was != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Poprzednie badanie: Zs ${formatNumber(was.zs, 3)} Ω '
              '(tylko do podglądu)',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (odd != null) warning(odd),
      ],
    );
  }

  Widget waitingList() {
    final theme = Theme.of(context);
    final byId = {for (final c in widget.p.circuits) c.id: c};
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        for (final (i, id) in points.indexed)
          if (byId[id] case final c?)
            ListTile(
              dense: true,
              selected: i == at,
              selectedTileColor: theme.colorScheme.secondaryContainer,
              leading: Text('${i + 1}'),
              title: Text(titleOf(c)),
              subtitle: Text(placeName(c.level, c.room)),
              trailing: QuickEntry.waiting(widget.p, test).contains(id)
                  ? null
                  : const Icon(Icons.check),
              onTap: () => go(i),
            ),
      ],
    );
  }
}
