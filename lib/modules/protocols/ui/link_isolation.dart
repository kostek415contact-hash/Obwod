import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/linking.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Ekran par: izolacja bez punktów i punkt bez izolacji. Zwraca zatwierdzone
/// pary albo null.
Future<Map<String, String>?> askLinks(BuildContext context, Unlinked u) =>
    Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => _LinkScreen(u)),
    );

class _LinkScreen extends StatefulWidget {
  const _LinkScreen(this.u);
  final Unlinked u;

  @override
  State<_LinkScreen> createState() => _LinkScreenState();
}

class _LinkScreenState extends State<_LinkScreen> {
  Unlinked get u => widget.u;

  bool byNumber = true;
  late Map<String, String> pairs = suggestLinks(u, byNumber: true);
  late Set<String> on = {...pairs.keys};

  /// Izolacja, dla której wybiera się punkt z listy po prawej.
  String? picking;

  void suggest(bool number) => setState(() {
    byNumber = number;
    pairs = suggestLinks(u, byNumber: number);
    on = {...pairs.keys};
    picking = null;
  });

  void take(String iso, String point) => setState(() {
    // punkt należy tylko do jednej izolacji
    pairs.removeWhere((_, p) => p == point);
    on.removeWhere((k) => !pairs.containsKey(k));
    pairs[iso] = point;
    on.add(iso);
    picking = null;
  });

  String describe(Circuit c) => [
    c.name.isEmpty ? 'bez nazwy' : c.name,
    if (c.zs != null) 'Zs ${formatNumber(c.zs)} Ω',
    if (c.room.isNotEmpty) c.room,
  ].join(' · ');

  String reading(Circuit c) {
    final v = c.iso['L-PE'] ?? c.iso.values.firstOrNull;
    return v ?? formatNumber(c.riso);
  }

  List<Circuit> get free => [
    for (final p in u.points)
      if (!pairs.containsValue(p.id)) p,
  ];

  Future<void> pickFromSheet(Circuit iso) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text('Punkt dla: ${iso.name}')),
          for (final p in free)
            ListTile(
              title: Text(describe(p)),
              onTap: () => Navigator.pop(c, p.id),
            ),
        ],
      ),
    );
    if (chosen != null && mounted) take(iso.id, chosen);
  }

  Widget row(Circuit iso, bool wide) {
    final colors = Theme.of(context).colorScheme;
    final point = u.points.where((p) => p.id == pairs[iso.id]).firstOrNull;
    return Material(
      color: picking == iso.id
          ? colors.secondaryContainer
          : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
        child: Row(
          children: [
            Checkbox(
              value: on.contains(iso.id),
              onChanged: point == null
                  ? null
                  : (v) =>
                        setState(() => v! ? on.add(iso.id) : on.remove(iso.id)),
            ),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    iso.name.isEmpty ? iso.symbol : iso.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Riso ${reading(iso)} MΩ',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: OutlinedButton(
                onPressed: () => wide
                    ? setState(() => picking = iso.id)
                    : pickFromSheet(iso),
                child: Text(
                  point == null ? 'wybierz punkt' : describe(point),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (point != null)
              IconButton(
                tooltip: 'Usuń propozycję',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() {
                  pairs.remove(iso.id);
                  on.remove(iso.id);
                }),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final small = Theme.of(context).textTheme.bodySmall;
    final left = ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      children: [
        for (final iso in u.isolations)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: row(iso, wide),
          ),
      ],
    );
    final asked = u.isolations.where((c) => c.id == picking).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Połącz izolacje z punktami')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Dobierz pary:'),
                ChoiceChip(
                  label: const Text('po numerach z miernika'),
                  selected: byNumber,
                  onSelected: (_) => suggest(true),
                ),
                ChoiceChip(
                  label: const Text('po kolei'),
                  selected: !byNumber,
                  onSelected: (_) => suggest(false),
                ),
              ],
            ),
          ),
          Expanded(
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: left),
                      const VerticalDivider(width: 1),
                      SizedBox(
                        width: 320,
                        child: ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            Text(
                              asked == null
                                  ? 'Wolne punkty. Kliknij pole przy '
                                        'izolacji, potem punkt.'
                                  : 'Wybierz punkt dla: ${asked.name}',
                              style: small,
                            ),
                            for (final p in free)
                              ListTile(
                                title: Text(describe(p)),
                                onTap: asked == null
                                    ? null
                                    : () => take(asked.id, p.id),
                              ),
                          ],
                        ),
                      ),
                    ],
                  )
                : left,
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton(
                onPressed: on.isEmpty
                    ? null
                    : () => Navigator.pop(context, {
                        for (final id in on) id: pairs[id]!,
                      }),
                child: Text('Połącz zaznaczone (${on.length})'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
