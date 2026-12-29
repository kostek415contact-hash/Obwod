import 'package:flutter/material.dart';

/// Karta z nagłówkiem, jedna z sekcji ekranu protokołu.
class Section extends StatelessWidget {
  const Section(this.title, this.children, {this.action, super.key});
  final String title;
  final Widget? action;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              ?action,
            ],
          ),
          const SizedBox(height: 4),
          ...children,
        ],
      ),
    ),
  );
}

/// Dwie przewijane kolumny obok siebie.
class TwoColumns extends StatelessWidget {
  const TwoColumns(this.left, this.right, {super.key});
  final List<Widget> left, right;

  Widget column(List<Widget> children) => Expanded(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1300),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [column(left), column(right)],
        ),
      ),
    ),
  );
}
