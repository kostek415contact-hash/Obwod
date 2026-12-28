import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';

/// Badanie, którego kolumny pokazuje tabela i którego ocenę widać przy punkcie.
enum Test {
  loop('Pętla zwarcia'),
  rcd('RCD'),
  insulation('Izolacja'),
  continuity('Ciągłość');

  const Test(this.label);
  final String label;

  /// null, gdy badanie nie dotyczy punktu (brak RCD).
  Verdict? verdict(Protocol p, Circuit c) {
    final a = p.assessCircuit(c);
    return switch (this) {
      Test.loop => a.loop,
      Test.rcd => a.rcd,
      Test.insulation => a.insulation,
      Test.continuity =>
        c.pe == null ? Verdict.incomplete : a.continuity ?? Verdict.ok,
    };
  }
}

typedef _Column = ({String title, double width, Widget Function(Circuit) cell});

/// Tabela do wpisywania na dużym ekranie; każda zmiana zapisuje się od razu.
class CircuitTable extends StatelessWidget {
  const CircuitTable(
    this.p,
    this.groups,
    this.test, {
    required this.numbers,
    required this.selected,
    required this.onSelect,
    required this.change,
    required this.onEdit,
    required this.onDuplicate,
    required this.onRemove,
    this.own = const {},
    this.sheet = false,
    super.key,
  });

  /// Arkusz: wszystkie pomiary punktu w jednym wierszu.
  final bool sheet;

  /// Własne zabezpieczenia do listy rodzajów.
  final Map<String, double> own;
  final Protocol p;
  final List<CircuitGroup> groups;
  final Test test;

  /// Numer punktu w całym protokole, według [Circuit.id].
  final Map<String, int> numbers;

  /// Zaznaczony punkt: ten, w którym stoi kursor.
  final String? selected;
  final void Function(Circuit) onSelect;
  final void Function(VoidCallback) change;
  final void Function(Circuit) onEdit, onDuplicate, onRemove;

  static const _dense = InputDecoration(
    isDense: true,
    filled: false,
    contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 9),
    border: OutlineInputBorder(),
  );

  /// Kratka arkusza: bez ramki, a ta z kursorem obwiedziona na żółto.
  static const _flat = InputDecoration(
    isDense: true,
    filled: false,
    contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 9),
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(4)),
      borderSide: BorderSide(color: Color(0xFFFFC43D), width: 2),
    ),
  );

  Widget _input(
    Circuit c,
    String column,
    String value,
    void Function(String) set, {
    TextInputType? keyboard,
    bool number = false,
    bool insulation = false,
    bool bad = false,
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
    child: TextFormField(
      key: ValueKey('${identityHashCode(c)} $column'),
      initialValue: value,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : keyboard,
      inputFormatters: number
          ? decimalInput
          : insulation
          ? insulationInput
          : null,
      textInputAction: TextInputAction.next,
      style: TextStyle(
        fontSize: 14,
        color: bad ? verdictColor(Verdict.fail) : null,
        fontWeight: bad ? FontWeight.bold : null,
      ),
      decoration: sheet ? _flat : _dense,
      onChanged: (v) => change(() => set(v.trim())),
    ),
  );

  static void _move(TraversalDirection to) =>
      FocusManager.instance.primaryFocus?.focusInDirection(to);

  /// „z p. 3”: numer punktu, w którym zrobiono wspólny pomiar.
  Widget _elsewhere(Circuit? source) =>
      Center(child: Text(source == null ? '—' : 'z p. ${numbers[source.id]}'));

  Circuit? _isoSource(Circuit c) => p.circuits
      .where((o) => !o.isoShared && c.symbol.isNotEmpty && o.symbol == c.symbol)
      .firstOrNull;

  Circuit? _rcdSource(Circuit c) => !c.hasRcd
      ? null
      : p.circuits
            .where(
              (o) => o.testsRcd && o.rcdMa == c.rcdMa && o.rcdType == c.rcdType,
            )
            .firstOrNull;

  /// Kolumny arkusza. Zabezpieczenie i RCD ustawia się w „Wszystkich polach”.
  List<_Column> _sheetColumns(Set<String> pairs) => [
    (
      title: 'Badany punkt',
      width: 190,
      cell: (c) => _input(c, 'name', c.name, (v) => c.name = v),
    ),
    (
      title: 'Zab.',
      width: 58,
      cell: (c) => Text(protectionLabel(c.type, formatNumber(c.amps ?? c.ia))),
    ),
    (
      title: 'Zs [Ω]',
      width: 76,
      cell: (c) => _number(
        c,
        'zs',
        c.zs,
        (v) => c.zs = v,
        bad: p.assessCircuit(c).loop == Verdict.fail,
      ),
    ),
    (
      title: 'Ik [A]',
      width: 52,
      cell: (c) => Text(formatNumber(c.shortCurrent(p.u0), 0)),
    ),
    (
      title: 't [ms]',
      width: 68,
      cell: (c) => c.testsRcd
          ? _number(c, 'time', c.rcdTime, (v) => c.rcdTime = v)
          : _elsewhere(_rcdSource(c)),
    ),
    (
      title: 'IΔ [mA]',
      width: 68,
      cell: (c) =>
          _tested(c, () => _number(c, 'trip', c.rcdTrip, (v) => c.rcdTrip = v)),
    ),
    for (final pair in pairs)
      (
        title: pair,
        width: 68,
        cell: (c) =>
            !isolationPairs(c.phases, p.networkOf(c), pen: c.pen).contains(pair)
            ? const Center(child: Text('—'))
            : c.isoShared
            ? _elsewhere(_isoSource(c))
            : _input(
                c,
                pair,
                c.iso[pair] ?? '',
                (v) => v.isEmpty ? c.iso.remove(pair) : c.iso[pair] = v,
                keyboard: TextInputType.visiblePassword,
                insulation: true,
              ),
      ),
    (
      title: 'R PE [Ω]',
      width: 68,
      cell: (c) => _number(c, 'pe', c.pe, (v) => c.pe = v),
    ),
    (
      title: 'Ocena',
      width: 130,
      cell: (c) {
        final a = p.assessCircuit(c);
        final text = switch (a.verdict) {
          Verdict.ok => '✓ dobra',
          Verdict.fail => '✕ ${a.problems.join(', ')}',
          Verdict.incomplete => 'brak pomiaru',
        };
        // ocena pojawia się płynnie po wpisaniu wyniku
        return Align(
          alignment: Alignment.centerLeft,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              text,
              key: ValueKey(text),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: a.verdict == Verdict.incomplete
                    ? null
                    : verdictColor(a.verdict),
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        );
      },
    ),
  ];

  Widget _number(
    Circuit c,
    String column,
    double? value,
    void Function(double?) set, {
    bool bad = false,
  }) => _input(
    c,
    column,
    formatNumber(value, 3),
    (v) => set(parseNumber(v)),
    number: true,
    bad: bad,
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
              () => _number(c, 'time', c.rcdTime, (v) => c.rcdTime = v),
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

  /// Nazwa i kolor paska nad kolumnami jednego badania.
  static (String, Color)? _band(String column) => switch (column) {
    'Zs [Ω]' || 'Ik [A]' => ('Pętla zwarcia', const Color(0xFFFFC43D)),
    't [ms]' || 'IΔ [mA]' => ('RCD', const Color(0xFF14559E)),
    'R PE [Ω]' => ('PE', const Color(0xFF55595F)),
    'Badany punkt' || 'Zab.' || 'Ocena' => null,
    _ => ('Izolacja', const Color(0xFF1B7F3A)),
  };

  Widget _bands(List<_Column> columns) {
    final spans = <((String, Color)?, double)>[];
    for (final c in columns) {
      final band = _band(c.title);
      if (spans.isNotEmpty && spans.last.$1 == band) {
        spans.last = (band, spans.last.$2 + c.width + 6);
      } else {
        spans.add((band, c.width + 6));
      }
    }
    return Row(
      children: [
        const SizedBox(width: 36),
        for (final (band, width) in spans)
          Container(
            width: width,
            height: 22,
            alignment: Alignment.center,
            color: band?.$2,
            child: band == null
                ? null
                : Text(
                    band.$1,
                    style: TextStyle(
                      color: band.$2.computeLuminance() > 0.4
                          ? Colors.black
                          : Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
      ],
    );
  }

  /// Działania na wierszu: w arkuszu w jednym menu, żeby zmieścić kolumny.
  Widget _actions(Circuit c) {
    final actions = [
      (Icons.open_in_full, 'Wszystkie pola', onEdit),
      (Icons.copy, 'Powiel bez wyników', onDuplicate),
      (Icons.delete_outline, 'Usuń punkt', onRemove),
    ];
    if (sheet) {
      return SizedBox(
        width: 40,
        height: 36,
        child: PopupMenuButton<void Function(Circuit)>(
          tooltip: 'Wszystkie pola, powielanie, usuwanie',
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.more_vert, size: 18),
          onSelected: (action) => action(c),
          itemBuilder: (_) => [
            for (final (_, label, action) in actions)
              PopupMenuItem(value: action, child: Text(label)),
          ],
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (icon, tip, action) in actions)
          IconButton(
            icon: Icon(icon, size: 18),
            tooltip: tip,
            visualDensity: VisualDensity.compact,
            onPressed: () => action(c),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, size) => _table(context, size.maxWidth));

  Widget _table(BuildContext context, double available) {
    var columns = _columns();
    final theme = Theme.of(context);
    var width =
        columns.fold(0.0, (s, c) => s + c.width + 6) +
        36 +
        (sheet ? 40 : 30 + 132);
    // ocena w arkuszu bierze całe wolne miejsce
    if (sheet && available > width + 16) {
      final last = columns.last;
      columns = [
        ...columns.take(columns.length - 1),
        (
          title: last.title,
          width: last.width + available - width - 16,
          cell: last.cell,
        ),
      ];
      width = available - 16;
    }
    final rows = <Object>[
      for (final g in groups) ...[g, ...g.circuits],
    ];
    Widget cell(double w, Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: SizedBox(width: w, child: child),
    );
    return _Sideways(
      child: SizedBox(
        width: width + 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (sheet)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: _bands(columns),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  SizedBox(width: 36, child: const Text('Lp.')),
                  for (final c in columns)
                    cell(
                      c.width,
                      Text(c.title, style: theme.textTheme.labelMedium),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 88),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final row = rows[i];
                  if (row is CircuitGroup) {
                    final name = placeName(row.floor, row.room);
                    final title = Text(
                      name.isEmpty ? 'Obiekt' : name,
                      style: theme.textTheme.titleSmall,
                    );
                    return sheet
                        ? Container(
                            height: 30,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.centerLeft,
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: title,
                          )
                        : Padding(
                            padding: const EdgeInsets.only(top: 12, bottom: 4),
                            child: title,
                          );
                  }
                  final c = row as Circuit;
                  final verdict = sheet ? null : test.verdict(p, c);
                  return Focus(
                    key: ValueKey(c.id),
                    canRequestFocus: false,
                    skipTraversal: true,
                    onFocusChange: (on) {
                      if (on) onSelect(c);
                    },
                    child: GestureDetector(
                      onTap: () => onSelect(c),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        decoration: BoxDecoration(
                          color: selected == c.id
                              ? theme.colorScheme.secondaryContainer
                              : sheet
                              ? theme.colorScheme.surfaceContainerLowest
                              : null,
                          border: sheet
                              ? Border(
                                  bottom: BorderSide(
                                    color: theme.colorScheme.outlineVariant,
                                  ),
                                )
                              : null,
                          borderRadius: sheet ? null : BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 36,
                              child: Text('${numbers[c.id]}'),
                            ),
                            for (final col in columns)
                              cell(col.width, col.cell(c)),
                            if (!sheet)
                              SizedBox(
                                width: 30,
                                child: verdict == null
                                    ? const Icon(Icons.remove, size: 20)
                                    : Tooltip(
                                        message: verdict.label,
                                        child: Icon(
                                          verdictIcon(verdict),
                                          color: verdictColor(verdict),
                                          size: 20,
                                        ),
                                      ),
                              ),
                            _actions(c),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Przewijanie w bok z widocznym paskiem, także myszą.
class _Sideways extends StatefulWidget {
  const _Sideways({required this.child});
  final Widget child;
  @override
  State<_Sideways> createState() => _SidewaysState();
}

class _SidewaysState extends State<_Sideways> {
  final controller = ScrollController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: controller,
    thumbVisibility: true,
    notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
    child: SingleChildScrollView(
      controller: controller,
      scrollDirection: Axis.horizontal,
      child: widget.child,
    ),
  );
}
