import 'package:flutter/material.dart';

import 'package:obwod/core/ui/theme.dart';

/// Przycisk paska akcji; [accent] to główne działanie ekranu.
class BarAction {
  const BarAction(this.label, this.onPressed, {this.accent = false, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool accent;
  final IconData? icon;
}

/// Ciemny pasek na dole z przyciskami w zasięgu kciuka.
class ActionBar extends StatelessWidget {
  const ActionBar(this.actions, {super.key, this.header});
  final List<BarAction> actions;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget button(BarAction a) {
      final label = Text(
        a.label,
        textAlign: TextAlign.center,
        maxLines: 2,
        style: const TextStyle(fontWeight: FontWeight.bold),
      );
      const padding = EdgeInsets.symmetric(horizontal: 8);
      return a.accent
          ? FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: p.onAccent,
                disabledBackgroundColor: const Color(0xFF3A4046),
                disabledForegroundColor: const Color(0xFF9AA1A8),
                padding: padding,
              ),
              onPressed: a.onPressed,
              child: label,
            )
          : OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                disabledForegroundColor: const Color(0xFF7E858C),
                side: const BorderSide(color: Color(0xFF6B737C)),
                padding: padding,
              ),
              onPressed: a.onPressed,
              child: label,
            );
    }

    return Material(
      color: p.bar,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (header != null) ...[header!, const SizedBox(height: 10)],
                  Row(
                    children: [
                      for (final (i, a) in actions.indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(flex: a.accent ? 4 : 3, child: button(a)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nagłówek grupy, opcjonalnie z wartością po prawej.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.value});
  final String text;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: Palette.of(context).muted,
      fontWeight: FontWeight.bold,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
      child: Row(
        children: [
          Expanded(child: Text(text, style: style)),
          if (value != null) Text(value!, style: style),
        ],
      ),
    );
  }
}

/// Kafelek z jedną liczbą.
class StatTile extends StatelessWidget {
  const StatTile(this.label, this.value, {super.key});
  final String label, value;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.all(3),
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: Palette.of(context).muted, fontSize: 12),
          ),
          FittedBox(
            child: Text(
              value,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Treść wyśrodkowana, o szerokości wygodnej do czytania.
class Narrow extends StatelessWidget {
  const Narrow({super.key, required this.child, this.width = 760});
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}
