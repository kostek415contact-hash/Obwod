import 'package:flutter/material.dart';

import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/ui/widgets.dart';

/// Opis pracy u klienta z datą; zwraca (dzień, tekst).
class VisitDialog extends StatefulWidget {
  const VisitDialog(this.day, this.text, {super.key});
  final DateTime day;
  final String text;
  @override
  State<VisitDialog> createState() => _VisitDialogState();
}

class _VisitDialogState extends State<VisitDialog> {
  late DateTime day = widget.day;
  late final text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: 'Opis pracy',
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Anuluj'),
      ),
      mainButton(context, 'Zapisz', () {
        final t = text.text.trim();
        if (t.isNotEmpty) Navigator.pop(context, (day, t));
      }),
    ],
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton.icon(
          icon: const Icon(Icons.event_outlined),
          label: Text(formatDay(day.millisecondsSinceEpoch)),
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: day,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null && mounted) setState(() => day = picked);
          },
        ),
        TextField(
          controller: text,
          autofocus: true,
          minLines: 4,
          maxLines: 10,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Co zostało zrobione'),
        ),
      ],
    ),
  );
}
