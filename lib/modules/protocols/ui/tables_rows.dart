part of 'tables.dart';

extension _Rows on _MeasureRowsState {
  Widget earth(int number, EarthRow r) {
    final soil = p.forms['earth.soil'] ?? '';
    final auto = tableKp(r.asHorizontal ? 'poziomy' : r.get('typ'), soil);
    return frame(r, 'Uziom $number: nazwa lub miejsce', 'Usuń uziom $number', [
      const Text('Sposób wykonania'),
      const SizedBox(height: 4),
      chips(electrodes, r.get('typ'), (v) {
        r.set('typ', v);
        // nowy rodzaj: Kp znowu z tablicy
        r.set('kp', '');
        r.set('jak', '');
      }),
      if (r.get('typ') == 'fundamentowy') ...[
        const SizedBox(height: 6),
        const Text(
          'Tablica nie daje Kp dla uziomu fundamentowego. Wpisz własne albo '
          'przyjmij jak dla poziomego.',
          style: TextStyle(fontSize: 12),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: const Text('Kp jak dla poziomego'),
            selected: r.asHorizontal,
            onSelected: (on) => change(() {
              r.set('jak', on ? '1' : '');
              r.set('kp', '');
              picked++;
            }),
          ),
        ),
      ],
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(child: field(r, 'r', 'RE [Ω]')),
          const SizedBox(width: 8),
          Expanded(
            child: field(r, 'kp', 'Kp', hint: auto.isEmpty ? null : auto),
          ),
          const SizedBox(width: 8),
          Expanded(child: field(r, 'ra', 'Ra [Ω]')),
        ],
      ),
      picks(r, 'ra', const ['10', '30', '100'], 'Ra'),
      result(
        r,
        r.corrected == null
            ? r.kp.isEmpty
                  ? 'Wybierz sposób wykonania i stan gruntu (pod uziomami) '
                        'albo wpisz Kp.'
                  : 'Kp ${r.kp}. Wpisz RE i Ra.'
            : 'R = RE × Kp (${r.kp}) = ${formatNumber(r.corrected)} Ω',
      ),
    ]);
  }

  Widget cable(int number, CableRow r) =>
      frame(r, 'Kabel $number: skąd – dokąd', 'Usuń kabel $number', [
        field(r, 'typ', 'Typ i przekrój', number: false),
        picks(r, 'typ', const ['YKY', 'YAKY', 'YDY', 'YDYp', 'N2XH', 'NA2XY']),
        const SizedBox(height: 4),
        chips(cableCores, r.get('zyly'), (v) => r.set('zyly', v)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: field(r, 'u', 'U próby [V]')),
            const SizedBox(width: 8),
            Expanded(child: field(r, 'ra', 'Ra [MΩ]')),
          ],
        ),
        picks(r, 'u', const ['500', '1000', '2500'], 'U'),
        const Text('Izolacja [MΩ], np. 500 lub >999'),
        const SizedBox(height: 6),
        readings(r),
        result(
          r,
          r.weakest.isEmpty
              ? 'Wpisz wyniki.'
              : 'Najsłabszy wynik: ${r.weakest} MΩ',
        ),
      ]);

  Widget machine(int number, MachineRow r) {
    final what = rowNames[r.survey]!;
    final motor = r.survey == 'motors';
    return frame(
      r,
      '$what $number: nazwa lub miejsce',
      'Usuń: ${what.toLowerCase()} $number',
      [
        chips(machineKinds[r.survey]!, r.kind, (v) => setKind(r, v)),
        const SizedBox(height: 8),
        field(
          r,
          'typ',
          motor
              ? 'Typ i moc [kW]'
              : r.survey == 'transformers'
              ? 'Typ i moc [kVA]'
              : 'Producent i typ',
          number: false,
        ),
        if (motor) ...[
          const SizedBox(height: 8),
          chips(
            const {'odbiorcze': 'odbiorcze', 'okresowe': 'okresowe'},
            r.get('tryb').isEmpty ? 'odbiorcze' : r.get('tryb'),
            (v) => r
              ..set('tryb', v)
              ..set('ra', ''),
          ),
          if (r.get('tryb') == 'okresowe') ...[
            const SizedBox(height: 8),
            field(r, 'un', 'Napięcie znamionowe [V]', hint: '400'),
            picks(r, 'un', const ['230', '400', '690'], 'Un'),
          ],
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: field(r, 'u', 'U próby [V]', hint: r.voltage)),
            const SizedBox(width: 8),
            Expanded(
              child: field(
                r,
                'ra',
                'Ra [MΩ]',
                hint: r.suggested.isEmpty ? null : r.suggested,
              ),
            ),
          ],
        ),
        picks(r, 'u', const ['500', '1000', '2500'], 'U'),
        const Text('Izolacja [MΩ], np. 500 lub >999'),
        const SizedBox(height: 6),
        readings(r),
        result(
          r,
          r.required.isEmpty
              ? 'Wpisz wartość wymaganą (z dokumentacji producenta).'
              : r.weakest.isEmpty
              ? 'Wpisz wyniki.'
              : 'Najsłabszy wynik: ${r.weakest} MΩ',
        ),
      ],
    );
  }

  void setKind(MachineRow r, String v) {
    r.set('rodzaj', v);
    // nowy rodzaj: wartości znowu domyślne
    r
      ..set('ra', '')
      ..set('u', '');
  }

  Widget cell(
    MeasureRow r,
    String name,
    double width, {
    bool number = true,
    String allowed = r'[0-9.,]',
    String? hint,
  }) => SizedBox(
    width: width,
    child: TextFormField(
      key: ValueKey('${r.id}.$name#$picked#grid'),
      initialValue: r.get(name),
      keyboardType: number ? TextInputType.visiblePassword : null,
      autocorrect: false,
      inputFormatters: number
          ? [FilteringTextInputFormatter.allow(RegExp(allowed))]
          : null,
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => change(() => r.set(name, v.trim())),
    ),
  );

  Widget choose(
    Map<String, String> options,
    String value,
    double width,
    void Function(String) set,
  ) => SizedBox(
    width: width,
    child: DropdownButton<String>(
      isExpanded: true,
      value: options.containsKey(value) ? value : null,
      items: [
        for (final o in options.entries)
          DropdownMenuItem(
            value: o.key,
            child: Text(o.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => change(() {
        set(v!);
        picked++;
      }),
    ),
  );

  /// Arkusz na szerokim ekranie: wiersz na element, Enter i strzałki między
  /// wierszami.
  Widget grid(List<InsulationRow> rows) {
    final motors = widget.survey == 'motors';
    final cables = widget.survey == 'cables';
    final pairs = {for (final r in rows) ...r.pairs};
    Widget head(String text, double width) => SizedBox(
      width: width,
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
    void move(TraversalDirection to) =>
        FocusManager.instance.primaryFocus?.focusInDirection(to);
    Widget line(List<Widget> cells) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final c in cells)
            Padding(padding: const EdgeInsets.only(right: 6), child: c),
        ],
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): () =>
            move(TraversalDirection.down),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            move(TraversalDirection.down),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            move(TraversalDirection.up),
      },
      // pasek zawsze widoczny: myszą bez niego nie przewinie się w bok
      child: Scrollbar(
        controller: sideways,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: sideways,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              line([
                head('Lp.', 32),
                head('Ocena', 110),
                head(cables ? 'Skąd – dokąd' : 'Nazwa lub miejsce', 200),
                head(cables ? 'Typ i przekrój' : 'Typ', 160),
                head(cables ? 'Żyły' : 'Rodzaj', 270),
                if (motors) head('Badanie', 130),
                if (motors) head('Un [V]', 70),
                head('U [V]', 70),
                head('Ra [MΩ]', 80),
                for (final pair in pairs) head(pair, 76),
              ]),
              for (final (i, r) in rows.indexed)
                KeyedSubtree(
                  key: ValueKey('${r.id}.row'),
                  child: line([
                    head('${i + 1}', 32),
                    SizedBox(
                      width: 110,
                      child: Text(
                        r.verdict == Verdict.incomplete
                            ? 'brak danych'
                            : r.verdict.label,
                        style: TextStyle(
                          color: color(r.verdict),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    cell(r, 'name', 200, number: false),
                    cell(r, 'typ', 160, number: false),
                    if (r is MachineRow)
                      choose(
                        machineKinds[r.survey]!,
                        r.kind,
                        270,
                        (v) => setKind(r, v),
                      )
                    else
                      choose(
                        cableCores,
                        r.get('zyly'),
                        270,
                        (v) => r.set('zyly', v),
                      ),
                    if (motors)
                      choose(
                        const {
                          'odbiorcze': 'odbiorcze',
                          'okresowe': 'okresowe',
                        },
                        r.get('tryb').isEmpty ? 'odbiorcze' : r.get('tryb'),
                        130,
                        (v) => r
                          ..set('tryb', v)
                          ..set('ra', ''),
                      ),
                    if (motors)
                      r.get('tryb') == 'okresowe'
                          ? cell(r, 'un', 70, hint: '400')
                          : head('—', 70),
                    cell(r, 'u', 70, hint: r is MachineRow ? r.voltage : null),
                    cell(
                      r,
                      'ra',
                      80,
                      hint: r is MachineRow && r.suggested.isNotEmpty
                          ? r.suggested
                          : null,
                    ),
                    for (final pair in pairs)
                      r.pairs.contains(pair)
                          ? cell(r, pair, 76, allowed: r'[0-9.,> ]')
                          : head('—', 76),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Usuń wiersz ${i + 1}',
                      onPressed: () async {
                        if (await confirm(context, 'Usunąć wiersz ${i + 1}?') &&
                            mounted) {
                          change(r.remove);
                        }
                      },
                    ),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
