import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Pole odczytu w wierszu listy. Enter przechodzi do pola niżej.
class InlineCell extends StatefulWidget {
  const InlineCell({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.focus,
    required this.next,
    required this.formatters,
    this.hint,
    this.keyboard = const TextInputType.numberWithOptions(decimal: true),
    this.fill,
  });

  final String label, value;
  final String? hint;
  final void Function(String) onChanged;
  final FocusNode focus;
  final VoidCallback next;
  final List<TextInputFormatter> formatters;
  final TextInputType keyboard;

  /// Ten sam wynik w pozostałych parach przewodów; null: nie ma czego.
  final VoidCallback? fill;

  @override
  State<InlineCell> createState() => _InlineCellState();
}

class _InlineCellState extends State<InlineCell> {
  late final text = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(InlineCell old) {
    super.didUpdateWidget(old);
    // zmiana z panelu albo cofnięcie; w trakcie pisania nic nie ruszać
    if (widget.value != old.value &&
        widget.value != text.text &&
        !widget.focus.hasFocus) {
      text.text = widget.value;
    }
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: ListenableBuilder(
      // podpis przed wartością dopiero, gdy jest co podpisać: inaczej
      // ucina podpowiedź w pustym polu
      listenable: Listenable.merge([text, widget.focus]),
      builder: (context, _) => TextField(
        controller: text,
        focusNode: widget.focus,
        keyboardType: widget.keyboard,
        inputFormatters: widget.formatters,
        textInputAction: TextInputAction.next,
        onChanged: widget.onChanged,
        onEditingComplete: widget.next,
        style: Theme.of(context).textTheme.bodyMedium,
        decoration: InputDecoration(
          isDense: true,
          prefixText: text.text.isEmpty && !widget.focus.hasFocus
              ? null
              : '${widget.label} ',
          hintText: widget.hint ?? widget.label,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 8,
          ),
          border: const OutlineInputBorder(),
          suffixIconConstraints: const BoxConstraints(maxWidth: 28),
          suffixIcon: widget.fill == null
              ? null
              : IconButton(
                  tooltip: 'Ten sam wynik w pozostałych parach',
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  icon: const Icon(Icons.content_copy),
                  onPressed: widget.fill,
                ),
        ),
      ),
    ),
  );
}
