import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/boards/data/device.dart' show makers;
import 'package:obwod/modules/protocols/data/products.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';

import 'package:obwod/modules/protocols/data/breakers.dart';
import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/shared.dart';

part 'device_panel_extras.dart';

const _amps = [6, 10, 13, 16, 20, 25, 32, 40, 50, 63];

/// Co pokazuje panel: samotny wyłącznik, cały obwód z wieloma punktami albo
/// jeden punkt w obwodzie.
enum PanelKind { single, breaker, point }

/// Panel jednej pozycji drzewa: różnicówka ma tylko swoje pola, wyłącznik
/// swoje, a RCBO jedne i drugie.
class DevicePanel extends StatelessWidget {
  const DevicePanel(
    this.p,
    this.c, {
    super.key,
    required this.change,
    required this.typed,
    required this.onDuplicate,
    required this.onRemove,
    this.onClose,
    this.onHide,
    this.onCopyAll,
    this.kind = PanelKind.single,
    this.onAddPoint,
    this.protocols = const [],
  });

  final Protocol p;
  final Circuit c;
  final void Function(VoidCallback) change, typed;
  final VoidCallback onDuplicate, onRemove;

  /// Wszystkie protokoły: producenci i własne zabezpieczenia użyte wcześniej.
  final List<Protocol> protocols;
  List<Circuit> get known => [for (final o in protocols) ...o.circuits];

  /// Panel wysunięty od dołu ma przycisk zamknięcia.
  final VoidCallback? onClose;

  /// Kopia całego obwodu albo różnicówki z obwodami.
  final VoidCallback? onCopyAll;

  /// Panel z boku można schować, żeby lista miała całą szerokość.
  final VoidCallback? onHide;

  final PanelKind kind;

  /// Dopisanie kolejnego gniazdka do tego bezpiecznika.
  final VoidCallback? onAddPoint;

  /// Zmiana w obwodzie idzie do wszystkich jego punktów.
  void apply(void Function(VoidCallback) how, VoidCallback run) => how(() {
    final points = kind == PanelKind.breaker ? pointsOf(p.circuits, c) : [c];
    run();
    if (points.length > 1) spreadBreaker(p.circuits, c, points);
  });

  bool get device => rcdOnly(c);
  bool get ownRcd => device || c.testsRcd;

  /// Pole liczbowe albo tekstowe; zapisuje w trakcie pisania.
  Widget field(
    String name,
    String label,
    String value,
    void Function(String) set, {
    bool number = true,
    String? helper,
    TextInputType? keyboard,
    List<TextInputFormatter>? formatters,
  }) => TextFormField(
    // inny obiekt po cofnięciu, synchronizacji albo podpowiedzi to nowe pole
    key: ValueKey(('pole', name, identityHashCode(c), _picked[c])),
    initialValue: value,
    keyboardType:
        keyboard ??
        (number ? const TextInputType.numberWithOptions(decimal: true) : null),
    inputFormatters: formatters ?? (number ? decimalInput : null),
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      isDense: true,
    ),
    onChanged: (v) => apply(typed, () => set(v)),
  );

  Widget reading(
    String name,
    String label,
    double? value,
    void Function(double?) set, {
    String? helper,
  }) => field(
    name,
    label,
    formatNumber(value, 3),
    (v) => set(parseNumber(v)),
    helper: helper,
  );

  Widget pair(Widget a, [Widget? b]) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        if (b != null) ...[const SizedBox(width: 8), Expanded(child: b)],
      ],
    ),
  );

  Widget chips<T>(
    BuildContext context,
    String title,
    List<(T, String)> options,
    T selected,
    void Function(T) pick,
  ) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (value, label) in options)
              ChoiceChip(
                label: Text(label),
                selected: value == selected,
                showCheckmark: false,
                onSelected: (_) => apply(change, () => pick(value)),
              ),
          ],
        ),
      ],
    ),
  );

  Widget tick(String label, bool value, void Function(bool)? set) =>
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        dense: true,
        visualDensity: VisualDensity.compact,
        title: Text(label),
        value: value,
        onChanged: set == null ? null : (v) => apply(change, () => set(v!)),
      );

  /// Zmiana danych różnicówki idzie też do obwodów za nią.
  void rcdData(void Function() run) {
    final behind = [
      for (final o in p.circuits)
        if (o.rcdShared && rcdSource(p.circuits, o)?.id == c.id) o,
    ];
    run();
    for (final o in behind) {
      linkRcd(o, c);
    }
  }

  List<Widget> rcdFields(BuildContext context) => [
    chips<int?>(
      context,
      'IΔn [mA]',
      [
        for (final ma in [10, 30, 100, 300]) (ma, '$ma'),
      ],
      c.rcdMa,
      (ma) => rcdData(() => c.rcdMa = ma),
    ),
    chips<String>(
      context,
      'Typ',
      [
        for (final t in ['AC', 'A', 'F', 'B', 'B+']) (t, t),
      ],
      c.rcdType,
      (t) => rcdData(() => c.rcdType = t),
    ),
    tick('Selektywna (S)', c.selective, (v) => rcdData(() => c.selective = v)),
    pair(
      reading('t', 't IΔn [ms]', c.rcdTime, (v) => c.rcdTime = v),
      field(
        't5',
        't 5×IΔn [ms]',
        formatNumber(c.rcdTime5, 0),
        (v) => c.rcdTime5 = parseNumber(v),
      ),
    ),
    pair(
      reading('ia', 'IΔ [mA]', c.rcdTrip, (v) => c.rcdTrip = v),
      reading('ud', 'U dotyk. [V]', c.touch, (v) => c.touch = v),
    ),
    tick('Przycisk TEST działa', c.rcdButton, (v) => c.rcdButton = v),
    ...product(
      context,
      suffix: ' RCD',
      models: rcdModels,
      maker: c.rcdMaker,
      model: c.rcdModel,
      of: (o) => (o.rcdMaker, o.rcdModel),
      setMaker: (v) => rcdData(() => c.rcdMaker = v),
      setModel: (v) => rcdData(() => c.rcdModel = v),
    ),
  ];

  List<Widget> loopFields() => [
    pair(
      reading('zs', 'Zs L-PE [Ω]', c.zs, (v) {
        c.zs = v;
        if (v != null) c.noLoop = false;
      }),
      reading('zn', 'Z L-N [Ω]', c.zn, (v) => c.zn = v),
    ),
    pair(reading('pe', 'R PE [Ω]', c.pe, (v) => c.pe = v)),
  ];

  List<Widget> breakerFields(BuildContext context) {
    // w obwodzie izolacja może być zapisana przy innym punkcie niż ten z RCBO
    final holder = kind == PanelKind.breaker
        ? isolationOf(pointsOf(p.circuits, c))
        : c;
    final pairs = isolationPairs(c.phases, p.networkOf(c), pen: c.pen);
    return [
      ...protection(context),
      chips<int>(
        context,
        'Fazy',
        const [(1, '1-fazowy'), (3, '3-fazowy')],
        c.phases,
        (n) => c.phases = n,
      ),
      if (kind != PanelKind.breaker) ...loopFields(),
      if (kind == PanelKind.single)
        tick('Osobny obwód (tu mierzę izolację)', !c.isoShared, (own) {
          c.isoShared = !own;
          if (own && c.symbol.isEmpty) c.symbol = nextSymbol(p.circuits);
        }),
      if (!c.isoShared || kind == PanelKind.breaker) ...[
        for (var i = 0; i < pairs.length; i += 2)
          pair(
            isolation(holder, pairs[i]),
            i + 1 < pairs.length ? isolation(holder, pairs[i + 1]) : null,
          ),
        sameForAll(holder, pairs),
        if (holder.riso != null && holder.iso.isEmpty)
          pair(
            reading('riso', 'Riso [MΩ]', holder.riso, (v) => holder.riso = v),
          ),
      ],
      ...product(
        context,
        models: breakerModels,
        maker: c.maker,
        model: c.breaker,
        of: (o) => (o.maker, o.breaker),
        setMaker: (v) => c.maker = v,
        setModel: (v) => c.breaker = v,
      ),
    ];
  }

  Widget isolation(Circuit c, String name) => field(
    'iso $name',
    'Riso $name [MΩ]',
    c.iso[name] ?? '',
    (v) {
      if (v.trim().isEmpty) {
        c.iso.remove(name);
      } else {
        c.iso[name] = v.trim();
        c.isoShared = false;
        // wpisana tu ręcznie należy do tego punktu
        if (c.symbol.isEmpty) c.symbol = nextSymbol(p.circuits);
      }
    },
    // wynik bywa „>999”, a na klawiaturze liczbowej nie ma znaku „>”
    keyboard: TextInputType.visiblePassword,
    formatters: insulationInput,
  );

  /// Puste pary dostają pierwszy wpisany wynik.
  Widget sameForAll(Circuit holder, List<String> pairs) {
    final first = pairs.map((n) => holder.iso[n]).nonNulls.firstOrNull;
    if (first == null || pairs.every(holder.iso.containsKey)) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      onPressed: () => apply(change, () {
        for (final n in pairs) {
          holder.iso.putIfAbsent(n, () => first);
        }
        _picked[c] = (_picked[c] ?? 0) + 1;
      }),
      icon: const Icon(Icons.content_copy, size: 16),
      label: Text('Uzupełnij puste: $first'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final numbers = rcdNumbers(p.circuits);
    final behind = device
        ? p.circuits.where((o) => o.rcdFrom == c.id && o.id != c.id).length
        : 0;
    final why = explain(p, c);
    final unusual = unusualOf(p, c, earlier(p, protocols)).toList();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  device
                      ? 'Różnicówka RCD${numbers[c.id]}'
                      : kind == PanelKind.point
                      ? 'Punkt w obwodzie ${c.symbol}'
                      : kind == PanelKind.breaker
                      ? 'Obwód ${c.symbol} · punktów: ${pointsOf(p.circuits, c).length}'
                      : c.testsRcd
                      ? 'Wyłącznik z różnicówką'
                      : 'Wyłącznik',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (onHide != null)
                IconButton(
                  tooltip: 'Zwiń panel',
                  onPressed: onHide,
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          if (why.isNotEmpty)
            Text(
              why.join('; '),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          for (final (reading, warning) in unusual) ...[
            Row(
              children: [
                Icon(Icons.warning_amber, color: Colors.amber.shade700),
                const SizedBox(width: 8),
                Expanded(child: Text('Wynik nietypowy. $warning')),
              ],
            ),
            TextButton(
              onPressed: () => change(() => keepReading(p, c, reading)),
              child: const Text('Zostaw, zmierzyłem tak'),
            ),
          ],
          if (kind != PanelKind.breaker) ...names(),
          if (!device && kind != PanelKind.point) symbolButton(context),
          if (boardsOf(p.circuits).length > 1 && kind != PanelKind.point)
            chips<String>(
              context,
              'Rozdzielnica',
              [for (final b in boardsOf(p.circuits)) (b, boardName(b))],
              c.board,
              (b) => moveToBoard(p.circuits, c, b),
            ),
          if (device) ...[
            ...rcdFields(context),
            const SizedBox(height: 8),
            Text('Za nią: $behind', style: theme.textTheme.bodySmall),
          ] else if (kind == PanelKind.point) ...[
            ...loopFields(),
            if (c.iso.isNotEmpty)
              Text(
                'Odczyt izolacji przy tym punkcie: '
                '${c.iso.entries.map((e) => '${e.key} ${e.value}').join(', ')}',
                style: theme.textTheme.bodySmall,
              ),
            network(context),
            more(context),
          ] else ...[
            ...breakerFields(context),
            tick('Z członem różnicowym (RCBO)', c.testsRcd, (on) {
              // wyłączenie nie kasuje wpisanych wyników po cichu
              if (on) {
                final above = rcdSource(p.circuits, c)?.id ?? '';
                c
                  ..rcbo = true
                  ..rcdShared = false
                  ..rcdFrom = above
                  ..rcdMa = 30
                  ..rcdType = 'A'
                  ..selective = false;
              } else if (!hasRcdReading(c)) {
                c.rcbo = false;
                unlinkRcd(c);
              }
            }),
            if (c.testsRcd && hasRcdReading(c))
              Text(
                'Żeby odznaczyć RCBO, najpierw wyczyść wyniki RCD.',
                style: theme.textTheme.bodySmall,
              ),
            if (c.testsRcd) ...rcdFields(context),
            network(context),
            more(context),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 4,
            children: [
              if (onAddPoint != null)
                FilledButton.tonalIcon(
                  onPressed: onAddPoint,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('punkt w obwodzie'),
                ),
              if (!device && kind != PanelKind.breaker)
                TextButton(
                  onPressed: onDuplicate,
                  child: const Text('Powiel punkt'),
                ),
              if (onCopyAll != null && kind != PanelKind.point)
                TextButton(
                  onPressed: onCopyAll,
                  child: Text(device ? 'Powiel z obwodami' : 'Powiel obwód'),
                ),
              if (kind != PanelKind.breaker)
                TextButton(onPressed: onRemove, child: const Text('Usuń')),
              if (onClose != null)
                FilledButton(onPressed: onClose, child: const Text('Gotowe')),
            ],
          ),
        ],
      ),
    );
  }
}
