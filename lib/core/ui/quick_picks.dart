import 'package:flutter/material.dart';

/// Rząd gotowych wartości do wstawienia jednym dotknięciem; przewija się w bok.
class QuickPicks extends StatelessWidget {
  const QuickPicks(
    this.values,
    this.pick, {
    this.label = '',
    this.selected,
    super.key,
  });

  /// Gdy podane, wybory pokazują, który jest zaznaczony.
  final bool Function(String)? selected;
  final Iterable<String> values;
  final ValueChanged<String> pick;
  final String label;

  @override
  Widget build(BuildContext context) {
    // łamane do kolejnych wierszy: na komputerze nie da się przewinąć w bok
    final chips = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final v in values)
          if (selected case final on?)
            ChoiceChip(
              label: Text(v),
              selected: on(v),
              onSelected: (_) => pick(v),
            )
          else
            ActionChip(label: Text(v), onPressed: () => pick(v)),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label.isNotEmpty)
            SizedBox(
              width: 68,
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          Expanded(child: chips),
        ],
      ),
    );
  }
}
