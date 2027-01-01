import 'package:flutter/material.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/products.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Typy wyłączników różnicowoprądowych do wyboru.
const rcdTypes = ['AC', 'A', 'F', 'B', 'B+'];

/// Punkty po kolei, jak w szybkim wpisywaniu: dotknięcie prądu zapisuje
/// zabezpieczenie i przechodzi dalej.
Future<void> enterFuses(
  BuildContext context,
  Protocol p,
  List<Circuit> points,
  void Function(VoidCallback) change,
) => showSheet<void>(context, (_) => _FuseEntry(p, points, change));

class _FuseEntry extends StatefulWidget {
  const _FuseEntry(this.protocol, this.points, this.change);
  final Protocol protocol;
  final List<Circuit> points;
  final void Function(VoidCallback) change;

  @override
  State<_FuseEntry> createState() => _FuseEntryState();
}

class _FuseEntryState extends State<_FuseEntry> {
  int at = 0;
  String type = 'B', rcdType = '';
  (String, double)? last;
  final symbol = TextEditingController(), name = TextEditingController();
  final maker = TextEditingController(), model = TextEditingController();
  final rcdMaker = TextEditingController(), rcdModel = TextEditingController();

  Circuit get c => widget.points[at];

  @override
  void initState() {
    super.initState();
    show(0);
  }

  @override
  void dispose() {
    for (final t in [symbol, name, maker, model, rcdMaker, rcdModel]) {
      t.dispose();
    }
    super.dispose();
  }

  /// Producent, model i typ RCD zostają z poprzedniego punktu, dopóki nie
  /// ma własnych: widać je w oknie i można zmienić.
  void show(int index) {
    at = index;
    symbol.text = c.symbol;
    name.text = c.name;
    for (final (field, own) in [
      (maker, c.maker),
      (model, c.breaker),
      (rcdMaker, c.rcdMaker),
      (rcdModel, c.rcdModel),
    ]) {
      if (own.isNotEmpty) field.text = own;
    }
    if (c.amps != null) type = c.type;
    if (c.rcdType.isNotEmpty) rcdType = c.rcdType;
  }

  /// Opisy zapisuje też przy pomijaniu i cofaniu, a resztę tylko razem
  /// z zabezpieczeniem.
  void store([(String, double)? fuse]) => widget.change(() {
    c
      ..symbol = symbol.text.trim()
      ..name = name.text.trim();
    if (fuse == null) return;
    c
      ..type = fuse.$1
      ..amps = fuse.$2
      ..maker = maker.text.trim()
      ..breaker = model.text.trim();
    if (c.hasRcd) {
      c
        ..rcdType = rcdType
        ..rcdMaker = rcdMaker.text.trim()
        ..rcdModel = rcdModel.text.trim();
    }
  });

  void go(int index, [(String, double)? fuse]) {
    store(fuse);
    if (fuse != null) last = fuse;
    if (index >= widget.points.length) return Navigator.pop(context);
    setState(() => show(index));
  }

  String label((String, double) f) => protectionLabel(f.$1, formatNumber(f.$2));

  Widget chips(
    Iterable<String> values,
    String selected,
    void Function(String) pick,
  ) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final v in values)
        ChoiceChip(
          label: Text(v),
          selected: selected == v,
          onSelected: (_) => setState(() => pick(v)),
        ),
    ],
  );

  /// Producent i model: pola do wpisania i popularne serie pod nimi.
  List<Widget> product(
    String title,
    Map<String, List<String>> known,
    TextEditingController who,
    TextEditingController what,
  ) => [
    const SizedBox(height: 10),
    Row(
      children: [
        Expanded(
          child: TextField(
            controller: who,
            decoration: InputDecoration(labelText: 'Producent$title'),
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: what,
            decoration: InputDecoration(labelText: 'Model$title'),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ],
    ),
    const SizedBox(height: 6),
    chips(known.keys, who.text, (v) {
      if (who.text != v) what.clear();
      who.text = v;
    }),
    if (known[who.text] case final models?) ...[
      const SizedBox(height: 6),
      chips(models, what.text, (v) => what.text = v),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final readings = [
      if (c.zs != null) 'Zs ${formatNumber(c.zs)} Ω',
      if (c.hasRcd) 'RCD ${c.rcdMa} mA',
      if (c.amps != null) 'jest ${label((c.type, c.amps!))}',
    ].join(' · ');
    return SheetFrame(
      title: 'Zabezpieczenie ${at + 1} z ${widget.points.length}',
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Charakterystyka i prąd (prąd zapisuje i idzie dalej)'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in protectionTypes.entries)
                if (t.key != 'inne')
                  ChoiceChip(
                    label: Text(t.value),
                    selected: type == t.key,
                    onSelected: (_) => setState(() => type = t.key),
                  ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final a in fuseRatings)
                ActionChip(
                  label: Text('$a A'),
                  onPressed: () => go(at + 1, (type, double.parse(a))),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    store();
                    Navigator.pop(context);
                  },
                  child: const Text('Zamknij'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: last == null
                    ? mainButton(context, 'Pomiń', () => go(at + 1))
                    : mainButton(
                        context,
                        'Jak poprzedni: ${label(last!)}',
                        () => go(at + 1, last),
                      ),
              ),
            ],
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(readings)),
              TextButton(
                onPressed: at == 0 ? null : () => go(at - 1),
                child: const Text('Wstecz'),
              ),
              if (last != null)
                TextButton(
                  onPressed: () => go(at + 1),
                  child: const Text('Pomiń'),
                ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 140,
                child: TextField(
                  controller: symbol,
                  decoration: const InputDecoration(labelText: 'Oznaczenie'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nazwa punktu'),
                ),
              ),
            ],
          ),
          ...product('', breakerModels, maker, model),
          if (c.hasRcd) ...[
            const SizedBox(height: 10),
            const Text('Typ RCD'),
            chips(rcdTypes, rcdType, (v) => rcdType = v),
            ...product(' RCD', rcdModels, rcdMaker, rcdModel),
          ],
        ],
      ),
    );
  }
}

/// Typ RCD dla wielu pomiarów naraz: miernik go nie zapisuje.
Future<String?> pickRcdType(BuildContext context, int count) =>
    showSheet<String>(
      context,
      (c) => SheetFrame(
        title: 'Typ RCD w $count pomiarach',
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Uzupełnię później'),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Plik z miernika nie zawiera typu wyłącznika. Wybierz typ z '
              'obudowy. Gdy są różne, wybierz częstszy, a resztę popraw.',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in rcdTypes)
                  ActionChip(
                    label: Text(t),
                    onPressed: () => Navigator.pop(c, t),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
