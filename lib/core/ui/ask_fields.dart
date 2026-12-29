import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/util/input.dart';
import 'package:obwod/core/ui/sheets.dart';
import 'package:obwod/core/ui/quick_picks.dart';

/// Podpowiedzi zależne od innego pola, np. modele wybranego producenta:
/// numer tamtego pola i lista dla jego wartości. Zmiana tamtego pola czyści to.
typedef DependentPicks = (int, List<String> Function(String));

/// Okno z polami tekstowymi; zwraca wartości albo null po anulowaniu.
/// [validate] zwraca komunikat błędu lub null.
Future<List<String>?> askFields(
  BuildContext context,
  String title,
  Map<String, String> fields, {
  String? Function(List<String>)? validate,
  int lines = 1,
  Map<int, List<String>> choices = const {},
  Map<int, List<String>> picks = const {},
  Map<int, DependentPicks> dependent = const {},
}) => showSheet<List<String>>(
  context,
  (_) =>
      _FieldsDialog(title, fields, validate, lines, choices, picks, dependent),
  width: 620,
);

class _FieldsDialog extends StatefulWidget {
  const _FieldsDialog(
    this.title,
    this.fields,
    this.validate,
    this.lines,
    this.choices,
    this.picks,
    this.dependent,
  );
  final String title;
  final Map<String, String> fields;
  final String? Function(List<String>)? validate;
  final int lines;

  /// Pola o tych numerach to lista wyboru zamiast tekstu.
  final Map<int, List<String>> choices;

  /// Gotowe wartości pod polami o tych numerach.
  final Map<int, List<String>> picks;
  final Map<int, DependentPicks> dependent;
  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  late final controllers = [
    for (final v in widget.fields.values) TextEditingController(text: v),
  ];
  String? error;

  @override
  void initState() {
    super.initState();
    for (final MapEntry(key: i, value: (from, _)) in widget.dependent.entries) {
      var was = controllers[from].text;
      controllers[from].addListener(() {
        if (controllers[from].text == was) return;
        was = controllers[from].text;
        controllers[i].clear();
      });
    }
  }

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

  /// Pola liczbowe rozpoznawane po nazwie nie przyjmują liter.
  List<TextInputFormatter>? formatters(int i) {
    final l = label(i).toLowerCase();
    if (widget.lines > 1) return null;
    if (l.startsWith('telefon')) return phoneInput;
    if (l.startsWith('o ile procent')) return signedInput;
    final number =
        money(i) ||
        l == 'procent' ||
        l.contains('(%') ||
        l.contains('[a]') ||
        ['ilość', 'ile sztuk', 'minimum'].any(l.startsWith);
    return number ? decimalInput : null;
  }

  TextInputType? keyboard(int i) {
    final l = label(i).toLowerCase();
    if (widget.lines > 1) return TextInputType.multiline;
    if (l.startsWith('telefon')) return TextInputType.phone;
    if (l.startsWith('e-mail')) return TextInputType.emailAddress;
    return formatters(i) == null
        ? null
        : const TextInputType.numberWithOptions(decimal: true);
  }

  /// Nazwiska i adresy od wielkich liter, reszta tekstu zdaniami.
  TextCapitalization capitals(int i) {
    final l = label(i).toLowerCase();
    if (widget.lines > 1 || keyboard(i) != null) return TextCapitalization.none;
    return ['imię', 'adres'].any(l.startsWith)
        ? TextCapitalization.words
        : TextCapitalization.sentences;
  }

  InputDecoration decoration(int i) =>
      InputDecoration(labelText: label(i), suffixText: money(i) ? 'zł' : null);

  Widget field(int i) => TextField(
    controller: controllers[i],
    autofocus: i == 0,
    maxLines: widget.lines,
    keyboardType: keyboard(i),
    inputFormatters: formatters(i),
    textCapitalization: capitals(i),
    autocorrect: keyboard(i) != TextInputType.emailAddress,
    style: money(i)
        ? const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
        : null,
    onSubmitted: (_) => submit(),
    decoration: decoration(i),
  );

  Widget picked(int i, List<String> options) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [field(i), QuickPicks(options, (v) => controllers[i].text = v)],
  );

  /// Pole z gotowymi wartościami pod spodem albo samo.
  Widget typedField(int i) {
    if (widget.dependent[i] case (final from, final options)) {
      return ListenableBuilder(
        listenable: controllers[from],
        builder: (_, _) => picked(i, options(controllers[from].text)),
      );
    }
    final options = widget.picks[i];
    return options == null || options.isEmpty ? field(i) : picked(i, options);
  }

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
            child: widget.choices.containsKey(i) ? choice(i) : typedField(i),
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
