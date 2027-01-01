import 'package:flutter/material.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/pe6_apply.dart';

/// Wybór tego, co poza punktami wziąć z pliku. Null to rezygnacja z importu.
Future<List<Pe6Item>?> pickPe6Items(
  BuildContext context,
  List<Pe6Item> items,
) => showSheet<List<Pe6Item>>(
  context,
  (c) => StatefulBuilder(
    builder: (c, refresh) => SheetFrame(
      title: 'Dane z pliku PE6',
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Anuluj'),
        ),
        mainButton(
          c,
          'Importuj',
          () => Navigator.pop(c, [
            for (final i in items)
              if (i.selected) i,
          ]),
        ),
      ],
      child: Column(
        children: [
          for (final item in items)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: item.selected,
              onChanged: (v) => refresh(() => item.selected = v!),
              title: Text(item.label),
              subtitle: Text(
                item.current.isEmpty
                    ? item.value
                    : '${item.value}\nteraz: ${item.current}',
              ),
            ),
        ],
      ),
    ),
  ),
);
