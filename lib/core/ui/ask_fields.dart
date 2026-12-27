import 'package:flutter/material.dart';

import 'package:obwod/modules/scanner/ui/scanner.dart';
import 'package:obwod/core/ui/sheets.dart';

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
