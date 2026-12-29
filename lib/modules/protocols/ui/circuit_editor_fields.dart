part of 'circuit_editor.dart';

extension _Fields on _CircuitEditorState {
  Widget text(
    String label,
    String value,
    ValueChanged<String> set, {
    TextCapitalization capitals = TextCapitalization.sentences,
    bool picked = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: TextFormField(
      // po wyborze z podpowiedzi pole ma pokazać nową wartość
      key: picked ? ValueKey('$label $filled') : null,
      initialValue: value,
      textCapitalization: capitals,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (v) => update(() => set(v.trim())),
    ),
  );

  Widget number(String label, double? value, ValueChanged<double?> set) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(
          // pole In wypełniają też przyciski, więc musi się odświeżyć
          key: ValueKey(label == 'In [A]' ? '$label $filled' : label),
          initialValue: formatNumber(value, 3),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: decimalInput,
          textInputAction: TextInputAction.next,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (v) => v!.trim().isEmpty || parseNumber(v) != null
              ? null
              : 'To nie jest liczba',
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            suffixIcon: _CircuitEditorState.hints[label] == null
                ? null
                : hint(_CircuitEditorState.hints[label]!),
          ),
          onChanged: (v) => update(() => set(parseNumber(v))),
        ),
      );

  /// Przyciski jak przy zabezpieczeniu: gotowe, użyte wcześniej i własny.
  Widget choose(
    String label,
    Set<String> options,
    String selected,
    ValueChanged<String> set,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      chips(
        label,
        {
          for (final o in {...options, selected})
            if (o.isNotEmpty) o: o,
        },
        selected,
        // drugie dotknięcie odznacza
        (v) => set(v == selected ? '' : v),
      ),
      TextButton.icon(
        onPressed: () async {
          final v = await askFields(context, label, {label: ''});
          if (v != null && mounted) update(() => set(v[0].trim()));
        },
        icon: const Icon(Icons.add),
        label: Text('Własny: ${label.toLowerCase()}'),
      ),
    ],
  );

  /// Producent i model aparatu; [of] czyta tę samą parę z innych punktów.
  List<Widget> product(
    String makerLabel,
    String modelLabel,
    Map<String, List<String>> models,
    String maker,
    String model,
    (String, String) Function(Circuit) of,
    ValueChanged<String> setMaker,
    ValueChanged<String> setModel,
  ) {
    final seen = [
      for (final o in [...widget.known, ...widget.protocol.circuits]) of(o),
    ];
    return [
      choose(makerLabel, {...makers, for (final s in seen) s.$1}, maker, (v) {
        // model innego producenta nie pasuje
        if (v != maker) setModel('');
        setMaker(v);
      }),
      choose(
        modelLabel,
        {
          ...?models[maker],
          for (final s in seen)
            if (s.$1 == maker) s.$2,
        },
        model,
        setModel,
      ),
    ];
  }

  Future<void> addOwn() async {
    final v = await askFields(
      context,
      'Własne zabezpieczenie',
      {'Nazwa, np. gG 80 A': '', 'Prąd wyłączający Ia [A]': ''},
      validate: (v) => v[0].isEmpty || protectionTypes.containsKey(v[0])
          ? 'Wpisz nazwę inną niż B, C, D, gG i inne.'
          : (parseNumber(v[1]) ?? 0) <= 0
          ? 'Wpisz Ia w amperach.'
          : null,
    );
    if (v == null || !mounted) return;
    update(() {
      c
        ..type = v[0]
        ..ia = parseNumber(v[1]);
      filled++;
      protectionChanged(widget.protocol.circuits, c);
    });
  }

  Widget insulation() {
    final pairs = isolationPairs(c.phases, network, pen: c.pen);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Flexible(child: Text('Izolacja [MΩ], np. 500 lub >999')),
              hint(
                'Jeden pomiar na obwód, przy odłączonym zasilaniu. Wpisz tak, '
                'jak pokazuje miernik.',
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final pair in pairs)
                SizedBox(
                  width: 104,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextFormField(
                      key: ValueKey('$pair $filled'),
                      initialValue: c.iso[pair] ?? '',
                      // cyfry i znak „>” na jednej klawiaturze
                      keyboardType: TextInputType.visiblePassword,
                      inputFormatters: insulationInput,
                      textInputAction: TextInputAction.next,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: (v) =>
                          v!.trim().isEmpty || parseInsulation(v) != null
                          ? null
                          : 'Błąd',
                      decoration: InputDecoration(
                        labelText: pair,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (v) => update(() {
                        if (v.trim().isEmpty) {
                          c.iso.remove(pair);
                        } else {
                          c.iso[pair] = v.trim();
                        }
                      }),
                    ),
                  ),
                ),
            ],
          ),
          TextButton(
            onPressed: () {
              final first = pairs.map((p) => c.iso[p]).nonNulls.firstOrNull;
              if (first == null) return;
              update(() {
                for (final p in pairs) {
                  c.iso.putIfAbsent(p, () => first);
                }
                filled++;
              });
            },
            child: const Text('Uzupełnij puste pierwszą wartością'),
          ),
          if (c.iso.isEmpty && c.riso != null)
            Text('Wpisana wcześniej wartość: ${formatNumber(c.riso)} MΩ'),
        ],
      ),
    );
  }
}
