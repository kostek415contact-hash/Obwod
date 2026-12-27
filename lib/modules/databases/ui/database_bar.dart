import 'package:flutter/material.dart';

import 'package:obwod/modules/databases/data/databases.dart';

/// Pasek nad całym programem: na której bazie pracujesz. Widać go dopiero,
/// gdy baz jest więcej niż jedna.
class DatabaseBar extends StatelessWidget {
  const DatabaseBar(this.databases, this.child, {super.key});
  final Databases databases;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: databases,
    builder: (context, _) {
      if (databases.list.length < 2) return child;
      final test = databases.isTest;
      final scheme = Theme.of(context).colorScheme;
      return Column(
        children: [
          Material(
            color: test
                ? const Color(0xFFFFA000)
                : scheme.surfaceContainerHighest,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(
                    test
                        ? 'UWAGA: baza TESTOWA · ${databases.active.name}'
                        : 'Baza główna · ${databases.active.name}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: test ? Colors.black : scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: child,
            ),
          ),
        ],
      );
    },
  );
}
