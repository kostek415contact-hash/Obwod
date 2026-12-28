import 'package:flutter/material.dart';

import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/boards/data/device.dart' show makers;
import 'package:obwod/modules/sync/data/presence.dart';
import 'package:obwod/modules/protocols/data/products.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';

/// Pomiary jednego obwodu z oceną na bieżąco.
class CircuitEditor extends StatefulWidget {
  const CircuitEditor(
    this.protocol,
    this.circuit, {
    super.key,
    this.presence,
    this.position = 0,
    this.count = 1,
    this.own = const {},
    this.known = const [],
  });

  /// Punkty z innych protokołów: z nich biorą się własne producenty i modele.
  final List<Circuit> known;

  /// Własne zabezpieczenia z innych protokołów.
  final Map<String, double> own;

  /// Numer punktu (od zera) i liczba punktów, do przechodzenia po kolei.
  final int position, count;
  final EditPresence? presence;
  final Protocol protocol;
  final Circuit circuit;
  @override
  State<CircuitEditor> createState() => _CircuitEditorState();
}

class _CircuitEditorState extends State<CircuitEditor> {
  /// Kopia: wyjście bez zapisu niczego nie zmienia.
  late final c = Circuit.fromJson(widget.circuit.toJson());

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
      onChanged: (v) => setState(() => set(v.trim())),
    ),
  );

  Widget picks(Iterable<String> values, ValueChanged<String> set) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: QuickPicks(
      values.where((s) => s.isNotEmpty).toSet(),
      (v) => setState(() {
        set(v);
        filled++;
      }),
    ),
  );

  /// Dymek po dotknięciu znaku zapytania.
  Widget hint(String text) => Tooltip(
    message: text,
    triggerMode: TooltipTriggerMode.tap,
    showDuration: const Duration(seconds: 8),
    margin: const EdgeInsets.symmetric(horizontal: 16),
    padding: const EdgeInsets.all(10),
    child: const Padding(
      padding: EdgeInsets.all(10),
      child: Icon(Icons.help_outline, size: 20),
    ),
  );

  static const hints = {
    'In [A]': 'Prąd znamionowy z obudowy zabezpieczenia, np. 16 dla B16.',
    'Prąd wyłączający Ia [A]':
        'Prąd, przy którym zabezpieczenie wyłącza w wymaganym czasie. '
        'Z charakterystyki producenta.',
    'Pętla zwarcia Zs [Ω]':
        'Odczyt impedancji pętli L-PE w punkcie. Ocena liczy się sama.',
    'Ciągłość PE [Ω]': 'Rezystancja przewodu ochronnego z miernika.',
    'Czas zadziałania przy IΔn [ms]':
        'Czas z próby prądem równym prądowi znamionowemu RCD.',
    'Prąd zadziałania [mA]': 'Prąd, przy którym wyłącznik zadziałał.',
    'Napięcie dotykowe [V]': 'Odczyt UB z miernika.',
  };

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
            suffixIcon: hints[label] == null ? null : hint(hints[label]!),
          ),
          onChanged: (v) => setState(() => set(parseNumber(v))),
        ),
      );

  Widget chips<T>(
    String label,
    Map<T, String> options,
    T selected,
    ValueChanged<T> set,
  ) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label),
        for (final o in options.entries)
          ChoiceChip(
            label: Text(o.value),
            selected: o.key == selected,
            onSelected: (_) => setState(() => set(o.key)),
          ),
      ],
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
          if (v != null && mounted) setState(() => set(v[0].trim()));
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

  /// Własne: z innych protokołów, tego protokołu i właśnie dodane.
  Map<String, double> get own => {
    ...widget.own,
    ...ownProtections([widget.protocol]),
    if (!protectionTypes.containsKey(c.type) && c.ia != null) c.type: c.ia!,
  };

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
    setState(() {
      c
        ..type = v[0]
        ..ia = parseNumber(v[1]);
      filled++;
      protectionChanged(widget.protocol.circuits, c);
    });
  }

  /// Zmienia klucze pól izolacji po wypełnieniu ich przyciskiem.
  int filled = 0;

  /// Zapisuje i przechodzi o [step] punktów; 0 wraca do listy.
  void save(int step) => Navigator.pop(context, (c, step));

  String get network => widget.protocol.networkOf(c);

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
                      onChanged: (v) => setState(() {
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
              setState(() {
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

  @override
  Widget build(BuildContext context) {
    final a = widget.protocol.assessCircuit(c);
    return Scaffold(
      appBar: AppBar(
        title: Text('Punkt ${widget.position + 1} z ${widget.count}'),
        actions: [
          TextButton(onPressed: () => save(0), child: const Text('Zapisz')),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: widget.position > 0 ? () => save(-1) : null,
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('Poprzedni'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => save(1),
                  icon: const Icon(Icons.chevron_right),
                  label: Text(
                    widget.position + 1 < widget.count
                        ? 'Następny'
                        : 'Nowy punkt',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          if (widget.presence case final presence?) EditBanner(presence),
          ListTile(
            leading: Icon(
              verdictIcon(a.verdict),
              color: verdictColor(a.verdict),
            ),
            title: Text('Ocena: ${a.verdict.label}'),
            subtitle: Text(
              [
                if (a.zsMax != null)
                  'Zs dopuszczalna ${formatNumber(a.zsMax, 3)} Ω',
                ...a.problems,
              ].join(', '),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  text(
                    'Nazwa obwodu / punkt',
                    c.name,
                    (v) => c.name = v,
                    picked: true,
                  ),
                  picks(
                    const [
                      'Gniazdo',
                      'Oświetlenie',
                      'Płyta',
                      'Piekarnik',
                      'Pralka', //
                      'Zmywarka', 'Bojler',
                    ],
                    (v) {
                      final next = nextNumber(widget.protocol.circuits, v);
                      c.name = next > 1 ? '$v $next' : v;
                    },
                  ),
                  text(
                    'Symbol (np. F1)',
                    c.symbol,
                    (v) => c.symbol = v,
                    capitals: TextCapitalization.characters,
                  ),
                  text(
                    'Budynek (puste: jeden)',
                    c.building,
                    (v) => c.building = v,
                    picked: true,
                  ),
                  picks([
                    for (final o in widget.protocol.circuits) o.building,
                    'Dom',
                    'Garaż',
                    'Budynek gospodarczy',
                  ], (v) => c.building = v),
                  text(
                    'Piętro / część budynku',
                    c.floor,
                    (v) => c.floor = v,
                    picked: true,
                  ),
                  picks([
                    for (final o in widget.protocol.circuits) o.floor,
                    'Parter',
                    '1 piętro',
                    'Piwnica',
                  ], (v) => c.floor = v),
                  text(
                    'Pomieszczenie / rozdzielnica',
                    c.room,
                    (v) => c.room = v,
                    picked: true,
                  ),
                  picks([
                    for (final o in widget.protocol.circuits) o.room,
                    'Kuchnia',
                    'Salon',
                    'Łazienka',
                    'Pokój',
                    'Korytarz',
                    'Garaż',
                  ], (v) => c.room = v),
                  chips(
                    'Obwód',
                    {1: '1-fazowy', 3: '3-fazowy'},
                    c.phases,
                    (v) => c.phases = v,
                  ),
                  chips(
                    'Zabezpieczenie',
                    {
                      ...protectionTypes,
                      for (final name in own.keys) name: name,
                    },
                    c.type,
                    (v) {
                      c.type = v;
                      if (own[v] case final ia?) c.ia = ia;
                      filled++;
                      protectionChanged(widget.protocol.circuits, c);
                    },
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: addOwn,
                      icon: const Icon(Icons.add),
                      label: const Text('Własne zabezpieczenie'),
                    ),
                  ),
                  if (hasRatedCurrent(c.type))
                    number('In [A]', c.amps, (v) {
                      if (v != c.amps) {
                        protectionChanged(widget.protocol.circuits, c);
                      }
                      c.amps = v;
                    }),
                  if (hasRatedCurrent(c.type))
                    picks(
                      isFuse(c.type)
                          ? fuseRatings
                          : const [
                              '6',
                              '10',
                              '16',
                              '20',
                              '25',
                              '32',
                              '40',
                              '63',
                            ],
                      (v) {
                        c.amps = parseNumber(v);
                        protectionChanged(widget.protocol.circuits, c);
                      },
                    )
                  else
                    number('Prąd wyłączający Ia [A]', c.ia, (v) => c.ia = v),
                  if (isFuse(c.type) && c.amps != null && c.tripCurrent == null)
                    const Text(
                      'Tego prądu nie ma w tablicy gG. Dodaj własne '
                      'zabezpieczenie z Ia od producenta.',
                    ),
                  ...product(
                    'Producent',
                    'Model',
                    breakerModels,
                    c.maker,
                    c.breaker,
                    (o) => (o.maker, o.breaker),
                    (v) => c.maker = v,
                    (v) => c.breaker = v,
                  ),
                  chips(
                    'Układ sieci',
                    {for (final n in networks) n: n},
                    network,
                    (v) => c.network = v,
                  ),
                  number('Pętla zwarcia Zs [Ω]', c.zs, (v) => c.zs = v),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Obwód SELV / PELV'),
                    subtitle: const Text('Izolacja: minimum 0,5 MΩ przy 250 V'),
                    value: c.selv,
                    onChanged: (v) => setState(() {
                      c.selv = v;
                      c.testVoltage = v ? 250 : 500;
                    }),
                  ),
                  chips(
                    'Napięcie próby izolacji',
                    {250: '250 V', 500: '500 V', 1000: '1000 V'},
                    c.testVoltage,
                    (v) => c.testVoltage = v,
                  ),
                  if (network != 'TN-C')
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Bez osobnego PE (przewód PEN)'),
                      value: c.pen,
                      onChanged: (v) => setState(() => c.pen = v),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Izolacja zmierzona w innym punkcie'),
                    subtitle: const Text('Obwód mierzy się raz'),
                    value: c.isoShared,
                    onChanged: (v) => setState(() => c.isoShared = v),
                  ),
                  if (!c.isoShared) insulation(),
                  number('Ciągłość PE [Ω]', c.pe, (v) => c.pe = v),
                  chips<int?>(
                    'RCD',
                    {
                      null: 'brak',
                      10: '10 mA',
                      30: '30 mA',
                      100: '100 mA',
                      300: '300 mA',
                    },
                    c.rcdMa,
                    (v) => c.rcdMa = v,
                  ),
                  if (c.hasRcd) ...[
                    chips(
                      'Typ',
                      {'AC': 'AC', 'A': 'A', 'F': 'F', 'B': 'B', 'B+': 'B+'},
                      c.rcdType,
                      (v) => c.rcdType = v,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Ten RCD badany w innym punkcie'),
                      subtitle: const Text('Jeden wyłącznik bada się raz'),
                      value: c.rcdShared,
                      onChanged: (v) => setState(() => c.rcdShared = v),
                    ),
                  ],
                  if (c.testsRcd) ...[
                    ...product(
                      'Producent RCD',
                      'Model RCD',
                      rcdModels,
                      c.rcdMaker,
                      c.rcdModel,
                      (o) => (o.rcdMaker, o.rcdModel),
                      (v) => c.rcdMaker = v,
                      (v) => c.rcdModel = v,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Przycisk TEST działa'),
                      value: c.rcdButton,
                      onChanged: (v) => setState(() => c.rcdButton = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Selektywny (S)'),
                      value: c.selective,
                      onChanged: (v) => setState(() => c.selective = v),
                    ),
                    number(
                      'Czas zadziałania przy IΔn [ms]',
                      c.rcdTime,
                      (v) => c.rcdTime = v,
                    ),
                    number(
                      'Prąd zadziałania [mA]',
                      c.rcdTrip,
                      (v) => c.rcdTrip = v,
                    ),
                    number(
                      'Napięcie dotykowe [V]',
                      c.touch,
                      (v) => c.touch = v,
                    ),
                  ],
                  text('Uwagi do obwodu', c.note, (v) => c.note = v),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
