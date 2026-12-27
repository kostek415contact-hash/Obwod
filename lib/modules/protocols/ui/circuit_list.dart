import 'package:flutter/material.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';

/// Obwody protokołu z oceną każdego z nich.
class CircuitList extends StatelessWidget {
  const CircuitList(
    this.p, {
    required this.onEdit,
    required this.onRemove,
    super.key,
  });
  final Protocol p;
  final void Function(Circuit, int) onEdit;
  final void Function(int) onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, c) in p.circuits.indexed)
        Builder(
          builder: (context) {
            final a = p.assessCircuit(c);
            return Card(
              child: ListTile(
                leading: Icon(
                  verdictIcon(a.verdict),
                  color: verdictColor(a.verdict),
                ),
                title: Text('${i + 1}. ${c.name.isEmpty ? 'Obwód' : c.name}'),
                subtitle: Text(
                  [
                    if (c.zs != null)
                      'Zs ${formatNumber(c.zs)} / ${formatNumber(a.zsMax, 3)} Ω',
                    if (c.room.isNotEmpty) c.room,
                    if (c.rcdTime != null)
                      'RCD ${formatNumber(c.rcdTime, 0)} ms',
                    ...a.problems,
                  ].join(', '),
                ),
                onTap: () => onEdit(c, i),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Usuń obwód',
                  onPressed: () async {
                    if (await confirm(context, 'Usunąć obwód ${i + 1}?')) {
                      onRemove(i);
                    }
                  },
                ),
              ),
            );
          },
        ),
    ],
  );
}
