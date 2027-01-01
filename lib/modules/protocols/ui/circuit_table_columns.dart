part of 'circuit_table.dart';

extension _Columns on CircuitTable {
  Widget _input(
    Circuit c,
    String column,
    String value,
    void Function(String) set, {
    TextInputType? keyboard,
    bool number = false,
    bool insulation = false,
    bool bad = false,
    String? hint,
  }) => CallbackShortcuts(
    bindings: {
      for (final key in [
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
        LogicalKeyboardKey.arrowDown,
      ])
        SingleActivator(key): () => _move(TraversalDirection.down),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          _move(TraversalDirection.up),
    },
    child: TableInput(
      key: ValueKey('${identityHashCode(c)} $column'),
      value: value,
      asStored: (v) => number ? formatNumber(parseNumber(v), 3) : v.trim(),
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : keyboard,
      inputFormatters: number
          ? decimalInput
          : insulation
          ? insulationInput
          : null,
      style: TextStyle(
        fontSize: 14,
        color: bad ? verdictColor(Verdict.fail) : null,
        fontWeight: bad ? FontWeight.bold : null,
      ),
      decoration: (sheet ? CircuitTable._flat : CircuitTable._dense).copyWith(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 11),
      ),
      onChanged: (v) => (typed ?? change)(() => set(v.trim())),
    ),
  );

  static void _move(TraversalDirection to) =>
      FocusManager.instance.primaryFocus?.focusInDirection(to);

  /// „z p. 3”: numer punktu, w którym zrobiono wspólny pomiar.
  Widget _elsewhere(Circuit? source) =>
      Center(child: Text(source == null ? '—' : 'z p. ${numbers[source.id]}'));

  /// Sam pomiar przy 5×IΔn, gdy nie ma czasu przy IΔn.
  static String? _fiveTimes(Circuit c) =>
      c.rcdTime5 == null ? null : '5×: ${formatNumber(c.rcdTime5, 0)}';

  Widget _number(
    Circuit c,
    String column,
    double? value,
    void Function(double?) set, {
    bool bad = false,
    String? hint,
  }) => _input(
    c,
    column,
    formatNumber(value, 3),
    (v) => set(parseNumber(v)),
    number: true,
    bad: bad,
    hint: hint,
  );

  Widget _list<T>(T value, Map<T, String> options, void Function(T) set) =>
      DropdownButton<T>(
        value: options.containsKey(value) ? value : null,
        isExpanded: true,
        isDense: true,
        items: [
          for (final o in options.entries)
            DropdownMenuItem(value: o.key, child: Text(o.value)),
        ],
        onChanged: (v) => change(() => set(v as T)),
      );

  /// Odczyty RCD tylko tam, gdzie ten wyłącznik się bada.
  Widget _tested(Circuit c, Widget Function() field) =>
      c.testsRcd ? field() : const Center(child: Text('—'));

  List<_Column> _columns() {
    final pairs = <String>{
      for (final g in groups)
        for (final c in g.circuits)
          ...isolationPairs(c.phases, p.networkOf(c), pen: c.pen),
    };
    if (sheet) return _sheetColumns(pairs);
    return [
      (
        title: 'Badany punkt',
        width: 190,
        cell: (c) => _input(c, 'name', c.name, (v) => c.name = v),
      ),
      (
        title: 'Symbol',
        width: 66,
        // liczba pomiarów izolacji wyrównuje się po wyjściu z pola, żeby
        // wiersz nie zniknął w połowie pisania
        cell: (c) => Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (focused) {
            if (!focused) change(() => balanceInsulation(p.circuits));
          },
          child: _input(c, 'symbol', c.symbol, (v) => c.symbol = v),
        ),
      ),
      (
        title: 'Układ',
        width: 90,
        cell: (c) => _list(p.networkOf(c), {
          for (final n in networks) n: n,
        }, (v) => c.network = v),
      ),
      ...switch (test) {
        Test.loop => <_Column>[
          (
            title: 'Char.',
            width: 92,
            cell: (c) => _list(
              c.type,
              {...protectionTypes, for (final name in own.keys) name: name},
              (v) {
                c.type = v;
                if (own[v] case final ia?) c.ia = ia;
                protectionChanged(p.circuits, c);
              },
            ),
          ),
          (
            title: 'In / Ia [A]',
            width: 82,
            cell: (c) => hasRatedCurrent(c.type)
                ? _number(c, 'amps', c.amps, (v) {
                    if (v != c.amps) protectionChanged(p.circuits, c);
                    c.amps = v;
                  })
                : _number(c, 'ia', c.ia, (v) => c.ia = v),
          ),
          (
            title: 'Producent',
            width: 100,
            cell: (c) => _input(c, 'maker', c.maker, (v) => c.maker = v),
          ),
          (
            title: 'Model',
            width: 90,
            cell: (c) => _input(c, 'breaker', c.breaker, (v) => c.breaker = v),
          ),
          (
            title: 'Zs [Ω]',
            width: 82,
            cell: (c) => _number(c, 'zs', c.zs, (v) => c.zs = v),
          ),
          (
            title: 'Za [Ω]',
            width: 72,
            cell: (c) => Text(formatNumber(p.assessCircuit(c).zsMax, 3)),
          ),
          (
            title: 'Ik [A]',
            width: 64,
            cell: (c) => Text(formatNumber(c.shortCurrent(p.u0), 0)),
          ),
          (
            title: 'Z L-N [Ω]',
            width: 82,
            cell: (c) => _number(c, 'zn', c.zn, (v) => c.zn = v),
          ),
        ],
        Test.rcd => <_Column>[
          (
            title: 'IΔn',
            width: 92,
            cell: (c) => _list<int?>(c.rcdMa, {
              null: 'brak',
              for (final v in [10, 30, 100, 300]) v: '$v mA',
            }, (v) => c.rcdMa = v),
          ),
          (
            title: 'Typ',
            width: 66,
            cell: (c) => _list(c.rcdType, {
              for (final t in ['AC', 'A', 'F', 'B', 'B+']) t: t,
            }, (v) => c.rcdType = v),
          ),
          (
            title: 'Badać',
            width: 52,
            cell: (c) => c.hasRcd
                ? Checkbox(
                    value: !c.rcdShared,
                    onChanged: (v) => change(() => c.rcdShared = !(v ?? true)),
                  )
                : const Center(child: Text('—')),
          ),
          (
            title: 'Producent',
            width: 100,
            cell: (c) => _tested(
              c,
              () => _input(c, 'rcdMaker', c.rcdMaker, (v) => c.rcdMaker = v),
            ),
          ),
          (
            title: 'Model',
            width: 90,
            cell: (c) => _tested(
              c,
              () => _input(c, 'rcdModel', c.rcdModel, (v) => c.rcdModel = v),
            ),
          ),
          (
            title: 't [ms]',
            width: 76,
            cell: (c) => _tested(
              c,
              () => _number(
                c,
                'time',
                c.rcdTime,
                (v) => c.rcdTime = v,
                hint: _fiveTimes(c),
              ),
            ),
          ),
          (
            title: 'Ia [mA]',
            width: 76,
            cell: (c) => _tested(
              c,
              () => _number(c, 'trip', c.rcdTrip, (v) => c.rcdTrip = v),
            ),
          ),
          (
            title: 'UB [V]',
            width: 72,
            cell: (c) => _tested(
              c,
              () => _number(c, 'touch', c.touch, (v) => c.touch = v),
            ),
          ),
          (
            title: 'TEST',
            width: 52,
            cell: (c) => _tested(
              c,
              () => Checkbox(
                value: c.rcdButton,
                onChanged: (v) => change(() => c.rcdButton = v ?? true),
              ),
            ),
          ),
        ],
        Test.insulation => <_Column>[
          (
            title: 'U [V]',
            width: 76,
            cell: (c) => _list(c.testVoltage, {
              for (final v in [250, 500, 1000]) v: '$v',
            }, (v) => c.testVoltage = v),
          ),
          (
            title: 'Mierzyć',
            width: 60,
            cell: (c) => Checkbox(
              value: !c.isoShared,
              onChanged: (v) =>
                  change(() => measureInsulation(p.circuits, c, v ?? true)),
            ),
          ),
          for (final pair in pairs)
            (
              title: pair,
              width: 76,
              cell: (c) =>
                  !c.isoShared &&
                      isolationPairs(
                        c.phases,
                        p.networkOf(c),
                        pen: c.pen,
                      ).contains(pair)
                  ? _input(
                      c,
                      pair,
                      c.iso[pair] ?? '',
                      (v) => v.isEmpty ? c.iso.remove(pair) : c.iso[pair] = v,
                      // cyfry i znak „>” na jednej klawiaturze
                      keyboard: TextInputType.visiblePassword,
                      insulation: true,
                    )
                  : const Center(child: Text('—')),
            ),
        ],
        Test.continuity => <_Column>[
          (
            title: 'R PE [Ω]',
            width: 90,
            cell: (c) => _number(c, 'pe', c.pe, (v) => c.pe = v),
          ),
        ],
      },
    ];
  }
}
