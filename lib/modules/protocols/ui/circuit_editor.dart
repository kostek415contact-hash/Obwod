import 'package:flutter/material.dart';

import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/boards/data/device.dart' show makers;
import 'package:obwod/modules/sync/data/presence.dart';
import 'package:obwod/modules/protocols/data/products.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';

part 'circuit_editor_fields.dart';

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
  /// [setState] dla części ekranu w osobnych plikach.
  void update(VoidCallback f) => setState(f);

  /// Kopia: wyjście bez zapisu niczego nie zmienia.
  late final c = Circuit.fromJson(widget.circuit.toJson());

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

  /// Własne: z innych protokołów, tego protokołu i właśnie dodane.
  Map<String, double> get own => {
    ...widget.own,
    ...ownProtections([widget.protocol]),
    if (!protectionTypes.containsKey(c.type) && c.ia != null) c.type: c.ia!,
  };

  /// Zmienia klucze pól izolacji po wypełnieniu ich przyciskiem.
  int filled = 0;

  /// Zapisuje i przechodzi o [step] punktów; 0 wraca do listy.
  void save(int step) => Navigator.pop(context, (c, step));

  String get network => widget.protocol.networkOf(c);

  Widget nameField() =>
      text('Nazwa obwodu / punkt', c.name, (v) => c.name = v, picked: true);

  List<Widget> place() => [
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
    text('Piętro / część budynku', c.floor, (v) => c.floor = v, picked: true),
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
  ];

  List<Widget> protection() => [
    if (!rcdOnly(c)) ...breaker(),
    chips(
      'Układ sieci',
      {for (final n in networks) n: n},
      network,
      (v) => c.network = v,
    ),
  ];

  List<Widget> breaker() => [
    chips(
      'Obwód',
      {1: '1-fazowy', 3: '3-fazowy'},
      c.phases,
      (v) => c.phases = v,
    ),
    chips(
      'Zabezpieczenie',
      {...protectionTypes, for (final name in own.keys) name: name},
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
            : const ['6', '10', '16', '20', '25', '32', '40', '63'],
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
  ];

  /// To, co wpisuje się z miernika przy każdym punkcie.
  List<Widget> results() => [
    number('Pętla zwarcia Zs [Ω]', c.zs, (v) => c.zs = v),
    number('Pętla L-N [Ω], nieobowiązkowo', c.zn, (v) => c.zn = v),
    if (c.shortCurrentN(widget.protocol.u0) case final ik?)
      Text('Ik L-N: ${formatNumber(ik, 0)} A'),
    if (!c.isoShared) insulation(),
    number('Ciągłość PE [Ω]', c.pe, (v) => c.pe = v),
  ];

  /// Ustawienia próby i RCD.
  List<Widget> options() => [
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
    text('Uwagi do obwodu', c.note, (v) => c.note = v),
  ];

  /// Różnicówka osobno od wyłącznika: dane, połączenie i badanie.
  List<Widget> rcd() {
    final all = widget.protocol.circuits;
    final numbers = rcdNumbers(all);
    final source = c.rcdShared ? rcdSource(all, c) : null;
    final sources = [
      for (final o in all)
        if (o.testsRcd && o.id != c.id) o,
    ];
    return [
      chips<int?>(
        'IΔn',
        {null: 'brak', 10: '10 mA', 30: '30 mA', 100: '100 mA', 300: '300 mA'},
        c.rcdMa,
        (v) {
          c
            ..rcdMa = v
            ..rcdFrom = '';
          if (v == null) c.rcdShared = false;
        },
      ),
      if (c.hasRcd)
        chips(
          'Typ',
          {'AC': 'AC', 'A': 'A', 'F': 'F', 'B': 'B', 'B+': 'B+'},
          c.rcdType,
          (v) {
            c
              ..rcdType = v
              ..rcdFrom = '';
          },
        ),
      if (!rcdOnly(c) && !hasRcdReading(c)) ...[
        const Padding(
          padding: EdgeInsets.only(top: 12, bottom: 4),
          child: Text('Ten wyłącznik stoi za'),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final o in sources)
              ChoiceChip(
                label: Text(
                  'RCD${numbers[o.id]}: ${o.rcdMa} mA ${o.rcdType} · ${o.name}',
                ),
                selected: source?.id == o.id,
                onSelected: (_) => setState(() => linkRcd(c, o)),
              ),
            if (c.hasRcd)
              ChoiceChip(
                label: const Text('własną, badaną w tym punkcie'),
                selected: !c.rcdShared,
                onSelected: (_) => setState(() {
                  c
                    ..rcdShared = false
                    ..rcdFrom = '';
                }),
              ),
          ],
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
        number('Prąd zadziałania [mA]', c.rcdTrip, (v) => c.rcdTrip = v),
        number('Napięcie dotykowe [V]', c.touch, (v) => c.touch = v),
      ],
    ];
  }

  /// Na szerokim ekranie trzy kolumny: miejsce, zabezpieczenie i pomiary.
  Widget form() => LayoutBuilder(
    builder: (context, size) {
      if (size.maxWidth < 1100) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              nameField(),
              if (!rcdOnly(c)) ...results(),
              const SectionLabel('Zabezpieczenie'),
              ...protection(),
              const SectionLabel('Różnicówka (RCD)'),
              ...rcd(),
              const SectionLabel('Ustawienia'),
              ...options(),
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                maintainState: true,
                shape: const Border(),
                initiallyExpanded: c.name.isEmpty,
                title: const Text('Miejsce i symbol'),
                subtitle: Text(
                  [
                    c.room,
                    c.floor,
                    c.building,
                    c.symbol,
                  ].where((s) => s.isNotEmpty).join(' · '),
                ),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: place(),
              ),
            ],
          ),
        );
      }
      Widget column(List<Widget> sections) => Expanded(
        // Tab i Enter idą w dół kolumny, potem do następnej
        child: FocusTraversalGroup(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: sections,
            ),
          ),
        ),
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            column([
              Section('Punkt', [nameField(), ...place()]),
            ]),
            // na szerokim ekranie różnicówka ma własną kolumnę
            if (size.maxWidth >= 1400) ...[
              column([Section('Zabezpieczenie', protection())]),
              column([Section('Różnicówka (RCD)', rcd())]),
            ] else
              column([
                Section('Zabezpieczenie', protection()),
                Section('Różnicówka (RCD)', rcd()),
              ]),
            column([
              Section('Pomiary', [if (!rcdOnly(c)) ...results(), ...options()]),
            ]),
          ],
        ),
      );
    },
  );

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
      bottomNavigationBar: ActionBar([
        BarAction('Poprzedni', widget.position > 0 ? () => save(-1) : null),
        BarAction(
          widget.position + 1 < widget.count ? 'Następny' : 'Nowy punkt',
          () => save(1),
          accent: true,
        ),
      ]),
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
          Expanded(child: form()),
        ],
      ),
    );
  }
}
