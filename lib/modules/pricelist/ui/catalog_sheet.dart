import 'package:flutter/material.dart';

import 'package:obwod/modules/scanner/ui/search_field.dart';
import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/pricelist/data/codes.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';

/// Wybieranie pozycji z cennika: szukanie, skaner i licznik przy wierszu.
/// Wspólne dla wyceny i listy zakupów.
Future<void> pickFromPriceList(
  BuildContext context, {
  required List<PriceItem> items,
  required String emptyText,
  required String Function(PriceItem) subtitle,
  required int Function(PriceItem) quantity,
  required void Function(PriceItem item, int count) add,
  required void Function(PriceItem item) remove,
  String Function()? doneLabel,

  /// Przełącznik usługi / materiały (szukanie przegląda wszystko).
  bool byKind = false,
}) {
  var query = '';
  var kind = ItemKind.labor;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => StatefulBuilder(
      builder: (c, setSheet) {
        void plus(PriceItem i, [int count = 1]) =>
            setSheet(() => add(i, count));
        final list = [
          for (final i in items)
            if (query.isEmpty
                ? !byKind || i.kind == kind
                : matches('${i.name} ${i.code}', query))
              i,
        ];
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
          child: Column(
            children: [
              SearchField(
                hint: 'Nazwa lub kod…',
                onChanged: (v) => setSheet(() => query = v),
                onCode: (code) {
                  // kod z kartonu dodaje całe opakowanie
                  final found = findCode(items, code);
                  if (found != null) plus(found.item, found.pack);
                  return found != null;
                },
              ),
              if (byKind && query.isEmpty)
                SegmentedButton<ItemKind>(
                  segments: [
                    for (final k in ItemKind.values)
                      ButtonSegment(value: k, label: Text(k.label)),
                  ],
                  selected: {kind},
                  onSelectionChanged: (s) => setSheet(() => kind = s.first),
                ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(emptyText),
                ),
              Expanded(
                child: AppearList(
                  // inna zakładka to nowa lista od góry
                  key: ValueKey(kind),
                  count: list.length,
                  item: (context, n) {
                    final i = list[n];
                    return ListTile(
                      title: Text(i.name),
                      subtitle: Text(subtitle(i)),
                      onTap: () => plus(i),
                      trailing: QtyStepper(
                        qty: quantity(i),
                        onPlus: () => plus(i),
                        onMinus: () => setSheet(() => remove(i)),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  onPressed: () => Navigator.pop(c),
                  child: Text(doneLabel?.call() ?? 'Gotowe'),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
