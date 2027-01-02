part of 'device_panel.dart';

const _kinds = ['Gniazdo', 'Oświetlenie', 'Płyta', 'Piekarnik', 'Pralka'];
const _rooms = ['Kuchnia', 'Salon', 'Łazienka', 'Pokój', 'Korytarz', 'Garaż'];

final _unnamed = RegExp(r'^(Punkt|Pomiar|Obwód)?[\s\d/]*$');

/// Ile razy pole punktu wypełniono z podpowiedzi; pole musi się wtedy odświeżyć.
final _picked = Expando<int>();

/// Wybory i rzadziej używane ustawienia panelu.
extension _Extras on DevicePanel {
  Iterable<Circuit> get _seen => [...known, ...p.circuits];

  void _pick(VoidCallback run) => apply(change, () {
    run();
    _picked[c] = (_picked[c] ?? 0) + 1;
  });

  Widget suggestions(Iterable<String> values, ValueChanged<String> set) =>
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: QuickPicks(
          values.where((s) => s.isNotEmpty).toSet(),
          (v) => _pick(() => set(v)),
        ),
      );

  List<Widget> names() => [
    pair(
      field(
        'name',
        device ? 'Opis' : 'Nazwa (obwód / punkt)',
        c.name,
        (v) => c.name = v,
        number: false,
      ),
    ),
    // podpowiedzi tylko, dopóki nazwa nic nie mówi: inaczej zajmują miejsce
    if (!device && _unnamed.hasMatch(c.name))
      suggestions([
        for (final k in _kinds) batchNames(p.circuits, k, 1).single,
      ], (v) => c.name = v),
    pair(
      field('room', 'Pomieszczenie', c.room, (v) => c.room = v, number: false),
    ),
    if (c.room.isEmpty)
      suggestions([for (final o in p.circuits) o.room, ..._rooms], (v) {
        c.room = v;
      }),
  ];

  /// Gotowe, użyte wcześniej i własny; drugie dotknięcie odznacza.
  Widget choice(
    BuildContext context,
    String title,
    Set<String> options,
    String selected,
    void Function(String) set,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      chips<String>(
        context,
        title,
        [
          for (final o in {...options, selected})
            if (o.isNotEmpty) (o, o),
        ],
        selected,
        (v) => set(v == selected ? '' : v),
      ),
      TextButton.icon(
        onPressed: () async {
          final v = await askFields(context, title, {title: ''});
          if (v != null) apply(change, () => set(v[0].trim()));
        },
        icon: const Icon(Icons.add, size: 16),
        label: Text('Własny: ${title.toLowerCase()}'),
      ),
    ],
  );

  /// Producent, a po nim modele tego producenta.
  List<Widget> product(
    BuildContext context, {
    required Map<String, List<String>> models,
    required String maker,
    required String model,
    required (String, String) Function(Circuit) of,
    required void Function(String) setMaker,
    required void Function(String) setModel,
    String suffix = '',
  }) {
    final used = [for (final o in _seen) of(o)];
    return [
      choice(
        context,
        'Producent$suffix',
        {...makers, for (final u in used) u.$1},
        maker,
        (v) {
          // model innego producenta nie pasuje
          if (v != maker) setModel('');
          setMaker(v);
        },
      ),
      if (maker.isNotEmpty)
        choice(
          context,
          'Model$suffix',
          {
            ...?models[maker],
            for (final u in used)
              if (u.$1 == maker) u.$2,
          },
          model,
          setModel,
        ),
    ];
  }

  List<Widget> protection(BuildContext context) {
    final own = {
      ...ownProtections(protocols),
      ...ownProtections([p]),
      if (!protectionTypes.containsKey(c.type) && c.ia != null) c.type: c.ia!,
    };
    final ratings = isFuse(c.type)
        ? [for (final a in fuseRatings) double.parse(a)]
        : [for (final a in _amps) a.toDouble()];
    return [
      chips<String>(
        context,
        'Charakterystyka',
        [
          for (final t in protectionTypes.entries)
            if (t.key != 'inne') (t.key, t.value),
          for (final name in own.keys) (name, name),
          if (!protectionTypes.containsKey(c.type) && !own.containsKey(c.type))
            (c.type, c.type),
        ],
        c.type,
        (t) {
          c.type = t;
          if (own[t] case final ia?) c.ia = ia;
        },
      ),
      if (hasRatedCurrent(c.type))
        chips<double?>(
          context,
          'Prąd [A]',
          [
            for (final a in ratings) (a, formatNumber(a)),
            if (c.amps != null && !ratings.contains(c.amps))
              (c.amps, formatNumber(c.amps)),
          ],
          c.amps,
          (a) => c.amps = a,
        )
      else
        pair(
          reading('ia-own', 'Prąd wyłączający Ia [A]', c.ia, (v) {
            c.ia = v;
          }),
        ),
      TextButton.icon(
        onPressed: () async {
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
          if (v == null) return;
          apply(change, () {
            c
              ..type = v[0]
              ..ia = parseNumber(v[1]);
          });
        },
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Własne zabezpieczenie'),
      ),
    ];
  }

  Widget network(BuildContext context) => chips<String>(
    context,
    'Układ sieci',
    [for (final n in networks) (n, n)],
    p.networkOf(c),
    (n) => c.network = n,
  );

  /// Zmiana oznaczenia dopiero po zatwierdzeniu: w trakcie pisania „F12”
  /// obwód nie może na chwilę zlać się z „F1”.
  Widget symbolButton(BuildContext context) => TextButton.icon(
    onPressed: () async {
      final v = await askFields(context, 'Oznaczenie obwodu', {
        'Oznaczenie, np. F1': c.symbol,
      });
      if (v != null) apply(change, () => c.symbol = v[0].trim());
    },
    icon: const Icon(Icons.edit_outlined, size: 16),
    label: Text(
      c.symbol.isEmpty ? 'Dodaj oznaczenie' : 'Oznaczenie: ${c.symbol}',
    ),
  );

  Widget more(BuildContext context) => ExpansionTile(
    key: PageStorageKey('wiecej ${c.id}'),
    tilePadding: EdgeInsets.zero,
    shape: const Border(),
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    title: const Text('Więcej: próba, SELV, PEN, miejsce, uwagi'),
    children: [
      chips<int>(
        context,
        'Napięcie próby izolacji',
        const [(250, '250 V'), (500, '500 V'), (1000, '1000 V')],
        c.testVoltage,
        (v) => c.testVoltage = v,
      ),
      tick('Obwód SELV / PELV', c.selv, (v) {
        c
          ..selv = v
          ..testVoltage = v ? 250 : 500;
      }),
      if (p.networkOf(c) != 'TN-C')
        tick('Bez osobnego PE (przewód PEN)', c.pen, (v) => c.pen = v),
      pair(
        field(
          'building',
          'Budynek',
          c.building,
          (v) => c.building = v,
          number: false,
        ),
        field(
          'floor',
          'Piętro / część',
          c.floor,
          (v) => c.floor = v,
          number: false,
        ),
      ),
      pair(field('note', 'Uwagi', c.note, (v) => c.note = v, number: false)),
    ],
  );
}
