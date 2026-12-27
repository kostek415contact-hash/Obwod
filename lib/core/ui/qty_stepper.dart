import 'package:flutter/material.dart';

import 'package:obwod/core/util/money.dart';

/// Ile już dodano: przycisk minus, liczba i plus.
class QtyStepper extends StatelessWidget {
  const QtyStepper({
    super.key,
    required this.qty,
    required this.onMinus,
    required this.onPlus,
  });

  /// W tysięcznych częściach jednostki.
  final int qty;
  final VoidCallback onMinus, onPlus;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (qty > 0) ...[
        IconButton(
          tooltip: 'Odejmij',
          onPressed: onMinus,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Text(
          formatQty(qty),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ],
      IconButton(
        tooltip: 'Dodaj',
        onPressed: onPlus,
        icon: const Icon(Icons.add_circle),
      ),
    ],
  );
}
