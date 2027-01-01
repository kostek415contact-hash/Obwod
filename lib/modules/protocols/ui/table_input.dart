import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Pole w tabeli punktów. Pokazuje też zmiany zrobione poza nim (łączenie,
/// wypełnianie w dół), a nie nadpisuje tego, co właśnie jest pisane.
class TableInput extends StatefulWidget {
  const TableInput({
    required this.value,
    required this.asStored,
    required this.onChanged,
    required this.style,
    required this.decoration,
    this.keyboardType,
    this.inputFormatters,
    super.key,
  });
  final String value;

  /// Jak wpisany tekst będzie wyglądał po zapisaniu.
  final String Function(String text) asStored;
  final ValueChanged<String> onChanged;
  final TextStyle style;
  final InputDecoration decoration;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<TableInput> createState() => _TableInputState();
}

class _TableInputState extends State<TableInput> {
  late final text = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(TableInput old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value &&
        widget.value != widget.asStored(text.text)) {
      text.text = widget.value;
    }
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: text,
    keyboardType: widget.keyboardType,
    inputFormatters: widget.inputFormatters,
    textInputAction: TextInputAction.next,
    // prawy przycisk należy do wiersza; kopiowanie działa skrótami
    contextMenuBuilder: null,
    style: widget.style,
    decoration: widget.decoration,
    onChanged: widget.onChanged,
  );
}
