import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';

/// Wiersz nowego punktu pod obwodem: nazwa, Zs, R PE i Enter. Zostaje
/// otwarty, więc kolejne gniazdka wpisuje się jedno po drugim.
class PointEntry extends StatefulWidget {
  const PointEntry({
    super.key,
    required this.hint,
    required this.add,
    required this.close,
  });

  /// Nazwa, którą punkt dostanie, gdy pole zostanie puste.
  final String hint;
  final void Function(String name, double? zs, double? pe) add;
  final VoidCallback close;

  @override
  State<PointEntry> createState() => _PointEntryState();
}

class _PointEntryState extends State<PointEntry> {
  final name = TextEditingController();
  final zs = TextEditingController();
  final pe = TextEditingController();
  final first = FocusNode();

  @override
  void dispose() {
    for (final c in [name, zs, pe]) {
      c.dispose();
    }
    first.dispose();
    super.dispose();
  }

  void save() {
    widget.add(name.text, parseNumber(zs.text), parseNumber(pe.text));
    for (final c in [name, zs, pe]) {
      c.clear();
    }
    first.requestFocus();
  }

  Widget field(
    TextEditingController c,
    String label, {
    FocusNode? focus,
    String? hint,
    bool number = true,
    bool auto = false,
  }) => TextField(
    controller: c,
    focusNode: focus,
    autofocus: auto,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    textInputAction: TextInputAction.done,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      isDense: true,
    ),
    // bez tego Enter zabiera fokus z wiersza
    onEditingComplete: save,
  );

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final called = field(name, 'Nazwa', hint: widget.hint, number: false);
    final values = [
      Expanded(child: field(zs, 'Zs [Ω]', focus: first, auto: true)),
      const SizedBox(width: 8),
      Expanded(child: field(pe, 'R PE [Ω]')),
      IconButton(
        tooltip: 'Dodaj punkt',
        icon: const Icon(Icons.check),
        onPressed: save,
      ),
      IconButton(
        tooltip: 'Zamknij',
        icon: const Icon(Icons.close),
        onPressed: widget.close,
      ),
    ];
    // na telefonie nazwa ma własny wiersz, żeby pola się mieściły
    return Padding(
      padding: EdgeInsets.fromLTRB(narrow ? 8 : 32, 10, 4, 4),
      child: narrow
          ? Column(
              children: [
                called,
                const SizedBox(height: 12),
                Row(children: values),
              ],
            )
          : Row(
              children: [
                Expanded(child: called),
                const SizedBox(width: 8),
                Expanded(child: Row(children: values)),
              ],
            ),
    );
  }
}
