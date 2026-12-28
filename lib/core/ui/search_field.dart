import 'package:flutter/material.dart';

import 'package:obwod/modules/scanner/ui/scanner.dart';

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
      textInputAction: TextInputAction.search,
      autocorrect: false,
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
