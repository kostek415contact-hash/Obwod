import 'package:flutter/material.dart';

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
}) => showDialog<List<String>>(
  context: context,
  builder: (_) => _FieldsDialog(title, fields, validate, lines),
);

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog(this.title, this.fields, this.validate, this.lines);
  final String title;
  final Map<String, String> fields;
  final String? Function(List<String>)? validate;
  final int lines;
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
              child: TextField(
                controller: controllers[i],
                autofocus: i == 0,
                maxLines: widget.lines,
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  labelText: widget.fields.keys.elementAt(i),
                  border: const OutlineInputBorder(),
                ),
              ),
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

class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: TextField(
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}
