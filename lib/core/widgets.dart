import 'package:flutter/material.dart';

import '../modules/scanner/scanner.dart';
import 'money.dart';

Future<bool> confirm(BuildContext context, String question) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Tak'),
          ),
        ],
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
}) => showDialog<List<String>>(
  context: context,
  builder: (_) => _FieldsDialog(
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

  InputDecoration decoration(int i) => InputDecoration(
    labelText: widget.fields.keys.elementAt(i),
    border: const OutlineInputBorder(),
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
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < controllers.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: widget.choices.containsKey(i) ? choice(i) : field(i),
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Anuluj'),
      ),
      FilledButton(onPressed: submit, child: const Text('Zapisz')),
    ],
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
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(text)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Zamknij'),
          ),
        ],
      ),
    );
