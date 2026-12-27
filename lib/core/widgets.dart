import 'package:flutter/material.dart';

import '../modules/scanner/scanner.dart';
import 'money.dart';
import 'theme.dart';

/// Wspólny wygląd wyskakujących okien: na telefonie panel od dołu, na
/// komputerze okno na środku. Tytuł na górze, duże przyciski na dole.
Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) {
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
        constraints: const BoxConstraints(maxWidth: 460),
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
    required this.actions,
  });
  final String? title;
  final Widget child;

  /// Ostatni przycisk jest głównym i dostaje więcej miejsca.
  final List<Widget> actions;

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

/// Okno z polami tekstowymi; zwraca wartości albo null po anulowaniu.
/// [validate] zwraca komunikat błędu lub null.
Future<List<String>?> askFields(
  BuildContext context,
  String title,
  Map<String, String> fields, {
  String? Function(List<String>)? validate,
  int lines = 1,
  Map<int, List<String>> choices = const {},
  Set<int> scanFields = const {},
  void Function(int changed, List<TextEditingController> fields)? onChanged,
}) => showSheet<List<String>>(
  context,
  (_) => _FieldsDialog(
    title,
    fields,
    validate,
    lines,
    choices,
    scanFields,
    onChanged,
  ),
);

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog(
    this.title,
    this.fields,
    this.validate,
    this.lines,
    this.choices,
    this.scanFields,
    this.onChanged,
  );
  final String title;
  final Map<String, String> fields;
  final String? Function(List<String>)? validate;
  final int lines;

  /// Pola o tych numerach to lista wyboru zamiast tekstu.
  final Map<int, List<String>> choices;
  final Set<int> scanFields;
  final void Function(int, List<TextEditingController>)? onChanged;
  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  late final controllers = [
    for (final v in widget.fields.values) TextEditingController(text: v),
  ];
  String? error;

  @override
  void dispose() {
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void submit() {
    final values = [for (final c in controllers) c.text.trim()];
    final e = widget.validate?.call(values);
    if (e != null) {
      setState(() => error = e);
    } else {
      Navigator.pop(context, values);
    }
  }

  String label(int i) => widget.fields.keys.elementAt(i);
  bool money(int i) => label(i).contains('(zł');

  TextInputType? keyboard(int i) {
    final l = label(i).toLowerCase();
    if (widget.lines > 1) return TextInputType.multiline;
    if (money(i) || l.startsWith('ilość') || l.contains('(%')) {
      return const TextInputType.numberWithOptions(decimal: true);
    }
    if (l.startsWith('telefon')) return TextInputType.phone;
    if (l.startsWith('e-mail')) return TextInputType.emailAddress;
    return null;
  }

  InputDecoration decoration(int i) => InputDecoration(
    labelText: label(i),
    suffixText: money(i) ? 'zł' : null,
    suffixIcon: widget.scanFields.contains(i) && canScan
        ? IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Skanuj kod',
            onPressed: () async {
              final code = await scanCode(context);
              if (code == null || !mounted) return;
              // jeden materiał może mieć wiele kodów
              final old = controllers[i].text.trim();
              controllers[i].text = old.isEmpty ? code : '$old; $code';
            },
          )
        : null,
  );

  Widget field(int i) => TextField(
    controller: controllers[i],
    autofocus: i == 0,
    maxLines: widget.lines,
    keyboardType: keyboard(i),
    style: money(i)
        ? const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
        : null,
    onChanged: (_) => widget.onChanged?.call(i, controllers),
    onSubmitted: (_) => submit(),
    decoration: decoration(i),
  );

  Widget choice(int i) {
    final value = controllers[i].text;
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: decoration(i),
      items: [
        for (final v in {...widget.choices[i]!, value})
          DropdownMenuItem(value: v, child: Text(v)),
      ],
      onChanged: (v) => controllers[i].text = v ?? value,
    );
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: widget.title,
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Anuluj'),
      ),
      mainButton(context, 'Zapisz', submit),
    ],
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        for (var i = 0; i < controllers.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: widget.choices.containsKey(i) ? choice(i) : field(i),
          ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
  );
}

class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.onCode,
  });
  final String hint;
  final ValueChanged<String> onChanged;

  /// Kod ze skanera albo z czytnika USB (zatwierdzony Enterem). Zwraca true,
  /// gdy został obsłużony: wtedy pole się czyści.
  final bool Function(String code)? onCode;
  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void set(String text) {
    controller.text = text;
    widget.onChanged(text);
  }

  void code(String value) {
    if (value.trim().isEmpty) return;
    set(value.trim());
    if (widget.onCode!(value.trim())) set('');
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: TextField(
      controller: controller,
      onChanged: widget.onChanged,
      onSubmitted: widget.onCode == null ? null : code,
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: const Icon(Icons.search),
        suffixIcon: widget.onCode != null && canScan
            ? IconButton(
                icon: const Icon(Icons.qr_code_scanner),
                tooltip: 'Skanuj kod',
                onPressed: () async {
                  final value = await scanCode(context);
                  if (value != null && mounted) code(value);
                },
              )
            : null,
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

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
