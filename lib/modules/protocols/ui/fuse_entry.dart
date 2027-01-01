import 'package:flutter/material.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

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
  String type = 'B';
  (String, double)? last;
  final symbol = TextEditingController(), name = TextEditingController();

  Circuit get c => widget.points[at];

  @override
  void initState() {
    super.initState();
    show(0);
  }

  @override
  void dispose() {
    symbol.dispose();
    name.dispose();
    super.dispose();
  }

  void show(int index) {
    at = index;
    symbol.text = c.symbol;
    name.text = c.name;
    if (c.amps != null) type = c.type;
  }

  /// Opisy zapisuje też przy pomijaniu i cofaniu.
  void store([(String, double)? fuse]) => widget.change(() {
    c
      ..symbol = symbol.text.trim()
      ..name = name.text.trim();
    if (fuse != null) {
      c
        ..type = fuse.$1
        ..amps = fuse.$2;
    }
  });

  void go(int index, [(String, double)? fuse]) {
    store(fuse);
    if (fuse != null) last = fuse;
    if (index >= widget.points.length) return Navigator.pop(context);
    setState(() => show(index));
  }

  String label((String, double) f) => protectionLabel(f.$1, formatNumber(f.$2));

  @override
  Widget build(BuildContext context) {
    final readings = [
      if (c.zs != null) 'Zs ${formatNumber(c.zs)} Ω',
      if (c.amps != null) 'jest ${label((c.type, c.amps!))}',
    ].join(' · ');
    return SheetFrame(
      title: 'Zabezpieczenie ${at + 1} z ${widget.points.length}',
      actions: [
        OutlinedButton(
          onPressed: () {
            store();
            Navigator.pop(context);
          },
          child: const Text('Zamknij'),
        ),
        OutlinedButton(
          onPressed: at == 0 ? null : () => go(at - 1),
          child: const Text('Wstecz'),
        ),
        OutlinedButton(onPressed: () => go(at + 1), child: const Text('Pomiń')),
        if (last != null)
          mainButton(
            context,
            'Jak poprzedni: ${label(last!)}',
            () => go(at + 1, last),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (readings.isNotEmpty) Text(readings),
          Row(
            children: [
              SizedBox(
                width: 100,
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
          const SizedBox(height: 10),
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
        ],
      ),
    );
  }
}
