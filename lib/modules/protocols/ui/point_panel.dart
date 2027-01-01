import 'package:flutter/material.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/bulk.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';

const _amps = [6, 10, 13, 16, 20, 25, 32, 40, 50, 63];

/// Okienko wyłącznika albo, przy [rcd], różnicówki jednego punktu. [at] to miejsce
/// przycisku w oknie; bez niego (telefon) okienko wysuwa się od dołu.
Future<void> showPointPanel(
  BuildContext context,
  Protocol p,
  Circuit c,
  void Function(VoidCallback) change, {
  required VoidCallback onMore,
  bool rcd = false,
  Rect? at,
}) async {
  Widget panel(BuildContext dialog) => _Panel(p, c, change, rcd, () {
    Navigator.pop(dialog);
    onMore();
  });
  if (at == null || MediaQuery.sizeOf(context).width < 600) {
    return showSheet<void>(context, panel);
  }
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black26,
    builder: (dialog) => CustomSingleChildLayout(
      delegate: _Near(at),
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(12),
        color: Theme.of(dialog).colorScheme.surfaceContainerHigh,
        child: panel(dialog),
      ),
    ),
  );
}

/// Pod przyciskiem, a gdy się tam nie mieści, nad nim.
class _Near extends SingleChildLayoutDelegate {
  _Near(this.at);
  final Rect at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints(
    maxWidth: box.maxWidth < 456 ? box.maxWidth - 16 : 440,
    maxHeight: box.maxHeight - 16,
  );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final below = at.bottom + 4;
    final top = below + child.height <= size.height - 8
        ? below
        : at.top - child.height - 4;
    return Offset(
      at.left.clamp(8, size.width - child.width - 8),
      top.clamp(8, size.height - child.height - 8),
    );
  }

  @override
  bool shouldRelayout(_Near old) => old.at != at;
}

class _Panel extends StatefulWidget {
  const _Panel(this.p, this.c, this.change, this.rcd, this.onMore);
  final Protocol p;
  final Circuit c;
  final void Function(VoidCallback) change;
  final bool rcd;
  final VoidCallback onMore;

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  Circuit get c => widget.c;

  /// Powód, dla którego ostatni wybór nic nie zmienił.
  String? refused;

  void set(VoidCallback run) {
    widget.change(run);
    setState(() => refused = null);
  }

  /// Obwody stojące za różnicówką badaną w tym punkcie.
  List<Circuit> get behind => [
    for (final o in widget.p.circuits)
      if (o.rcdShared && rcdSource(widget.p.circuits, o)?.id == c.id) o,
  ];

  void rcd(int? ma, String type) {
    var skipped = 0;
    final linked = c.testsRcd ? behind : <Circuit>[];
    widget.change(() {
      skipped = setRcd([c], ma, type);
      if (skipped > 0) return;
      if (!c.testsRcd) c.rcdFrom = '';
      // zmiana w badaniu to ta sama różnicówka przy obwodach za nią
      for (final o in linked) {
        c.hasRcd ? linkRcd(o, c) : unlinkRcd(o);
      }
    });
    setState(
      () => refused = skipped > 0
          ? 'W tym punkcie jest wpisane badanie RCD, więc zostaje.'
          : null,
    );
  }

  /// Punkt tego samego miejsca stojący wyżej: do niego należy wspólny obwód.
  Circuit? get previous {
    final before = widget.p.circuits.takeWhile((o) => o.id != c.id);
    return before
        .where((o) => o.level == c.level && o.room == c.room && !o.noLoop)
        .lastOrNull;
  }

  String line(Circuit o) {
    final all = widget.p.circuits;
    final breaker = breakerLabel(o);
    return '${all.indexOf(o) + 1}. ${o.name}'
        '${breaker == '—' ? '' : ' · $breaker'}';
  }

  /// Podpięcie wyłącznika pod badaną różnicówkę.
  List<Widget> links() {
    final all = widget.p.circuits;
    final numbers = rcdNumbers(all);
    final mine = behind;
    final source = c.rcdShared ? rcdSource(all, c) : null;
    final sources = [
      for (final o in all)
        if (o.testsRcd && o.id != c.id) o,
    ];
    return [
      if (!rcdOnly(c) &&
          !hasRcdReading(c) &&
          mine.isEmpty &&
          sources.isNotEmpty)
        group('Wyłącznik stoi za', [
          for (final o in sources)
            chip(
              'RCD${numbers[o.id]}: ${rcdLabel(o)} · ${o.name}',
              source?.id == o.id,
              () => set(() => linkRcd(c, o)),
            ),
        ]),
      if (c.testsRcd) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            'Wyłączniki za RCD${numbers[c.id]} (${mine.length})',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ),
        for (final o in all)
          if (o.id != c.id && !rcdOnly(o) && !hasRcdReading(o))
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              visualDensity: VisualDensity.compact,
              title: Text(line(o)),
              subtitle: o.hasRcd && !mine.contains(o)
                  ? Text('teraz: ${rcdCell(widget.p, o)}')
                  : null,
              value: mine.contains(o),
              onChanged: (on) => set(() => on! ? linkRcd(o, c) : unlinkRcd(o)),
            ),
      ],
    ];
  }

  Widget group(String title, List<Widget> chips) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 6, children: chips),
      ],
    ),
  );

  Widget chip(String label, bool on, VoidCallback pick) => ChoiceChip(
    label: Text(label),
    selected: on,
    showCheckmark: false,
    onSelected: (_) => pick(),
  );

  @override
  Widget build(BuildContext context) {
    final before = previous;
    final locked =
        c.iso.isNotEmpty || c.riso != null || (!c.isoShared && before == null);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${widget.rcd ? 'Różnicówka' : 'Wyłącznik'}: '
            '${c.name.isEmpty ? 'punkt' : c.name}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (widget.rcd) ...[
            group('IΔn [mA]', [
              for (final ma in [10, 30, 100, 300])
                chip('$ma', c.rcdMa == ma, () => rcd(ma, c.rcdType)),
              chip('brak', !c.hasRcd, () => rcd(null, c.rcdType)),
            ]),
            if (c.hasRcd)
              group('Typ', [
                for (final t in ['AC', 'A', 'F', 'B', 'B+'])
                  chip(t, c.rcdType == t, () => rcd(c.rcdMa, t)),
              ]),
            if (refused != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  refused!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ...links(),
          ] else ...[
            group('Charakterystyka', [
              for (final t in protectionTypes.entries)
                if (t.key != 'inne')
                  chip(
                    t.value,
                    c.type == t.key,
                    () => set(() => c.type = t.key),
                  ),
            ]),
            group('Prąd [A]', [
              for (final a in _amps)
                chip('$a', c.amps == a, () => set(() => c.amps = a.toDouble())),
            ]),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              title: const Text('Osobny obwód (własny pomiar izolacji)'),
              value: !c.isoShared,
              onChanged: locked
                  ? null
                  : (own) => set(() {
                      c
                        ..isoShared = !own!
                        ..symbol = own
                            ? nextSymbol(widget.p.circuits)
                            : before!.symbol;
                    }),
            ),
          ],
          Row(
            children: [
              TextButton(
                onPressed: widget.onMore,
                child: const Text('Wszystkie pola'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Gotowe'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Miejsce przycisku w oknie, żeby okienko otworzyło się przy nim.
Rect? boxOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
}

String breakerLabel(Circuit c) => c.amps == null && c.ia == null
    ? '—'
    : protectionLabel(c.type, formatNumber(c.amps ?? c.ia));

String rcdLabel(Circuit c) => c.hasRcd ? '${c.rcdMa} mA ${c.rcdType}' : 'brak';

/// „RCD2: 30 mA A” przy badaniu, „za RCD2” przy obwodzie za nim.
String rcdCell(Protocol p, Circuit c) {
  if (!c.hasRcd) return 'brak';
  final numbers = rcdNumbers(p.circuits);
  if (c.testsRcd) return 'RCD${numbers[c.id]}: ${rcdLabel(c)}';
  final source = rcdSource(p.circuits, c);
  return source == null ? rcdLabel(c) : 'za RCD${numbers[source.id]}';
}
