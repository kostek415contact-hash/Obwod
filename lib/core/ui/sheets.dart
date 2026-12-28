import 'package:flutter/material.dart';

import 'package:obwod/core/ui/theme.dart';

/// Wspólny wygląd wyskakujących okien: na telefonie panel od dołu, na
/// komputerze okno na środku. Tytuł na górze, duże przyciski na dole.
Future<T?> showSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  double width = 460,
}) {
  if (MediaQuery.sizeOf(context).width < 600) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: builder(c),
      ),
    );
  }
  return showDialog<T>(
    context: context,
    builder: (c) => Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: builder(c),
      ),
    ),
  );
}

class SheetFrame extends StatelessWidget {
  const SheetFrame({
    super.key,
    this.title,
    required this.child,
    this.actions = const [],
    this.footer,
  });
  final String? title;
  final Widget child;

  /// Ostatni przycisk jest głównym i dostaje więcej miejsca.
  final List<Widget> actions;

  /// Własny układ przycisków zamiast jednego wiersza z [actions].
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              title!,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
          ),
        Flexible(child: SingleChildScrollView(child: child)),
        const SizedBox(height: 12),
        footer ??
            Row(
              children: [
                for (final (i, a) in actions.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    flex: i == actions.length - 1 && actions.length > 1 ? 2 : 1,
                    child: a,
                  ),
                ],
              ],
            ),
      ],
    ),
  );
}

/// Główny przycisk okna.
Widget mainButton(BuildContext context, String label, VoidCallback onPressed) {
  final p = Palette.of(context);
  return FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
    ),
    onPressed: onPressed,
    child: Text(label, textAlign: TextAlign.center),
  );
}

Future<bool> confirm(BuildContext context, String question) async =>
    await showSheet<bool>(
      context,
      (c) => SheetFrame(
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Anuluj'),
          ),
          mainButton(c, 'Tak', () => Navigator.pop(c, true)),
        ],
        child: Text(question, style: const TextStyle(fontSize: 16)),
      ),
    ) ??
    false;

/// Krótkie okno z treścią do przeczytania.
Future<void> showMessage(BuildContext context, String title, String text) =>
    showSheet<void>(
      context,
      (c) => SheetFrame(
        title: title,
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Zamknij'),
          ),
        ],
        child: Text(text),
      ),
    );
