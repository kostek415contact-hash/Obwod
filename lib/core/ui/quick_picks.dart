import 'package:flutter/material.dart';

/// Rząd gotowych wartości do wstawienia jednym dotknięciem; przewija się w bok.
class QuickPicks extends StatelessWidget {
  const QuickPicks(this.values, this.pick, {this.label = '', super.key});
  final Iterable<String> values;
  final ValueChanged<String> pick;
  final String label;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        if (label.isNotEmpty)
          SizedBox(
            width: 68,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
        for (final v in values)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ActionChip(label: Text(v), onPressed: () => pick(v)),
          ),
      ],
    ),
  );
}
