import 'package:flutter/material.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/boards/data/device.dart' show makers;
import 'package:obwod/modules/protocols/data/products.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

typedef BreakerChoice = ({
  String? type,
  double? amps,
  String? maker,
  String? model,
});

const _amps = ['6', '10', '13', '16', '20', '25', '32', '40', '50', '63'];

/// Pyta o to, co wspólne dla zaznaczonych obwodów. Nic nie jest wybrane z
/// góry: zmienia się tylko to, co ktoś dotknie.
Future<BreakerChoice?> askProtection(
  BuildContext context,
  List<Circuit> known, {
  required int circuits,
}) {
  String? type, maker, model;
  double? amps;
  return showSheet<BreakerChoice>(
    context,
    (sheet) => StatefulBuilder(
      builder: (context, refresh) {
        Widget chips(
          String title,
          Iterable<(String, String)> options,
          String? selected,
          void Function(String?) pick,
        ) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (value, label) in options)
                    ChoiceChip(
                      label: Text(label),
                      selected: value == selected,
                      showCheckmark: false,
                      onSelected: (on) =>
                          refresh(() => pick(on ? value : null)),
                    ),
                ],
              ),
            ],
          ),
        );
        final ratings = type != null && isFuse(type!) ? fuseRatings : _amps;
        final models = {
          ...?breakerModels[maker],
          for (final c in known)
            if (c.maker == maker && c.breaker.isNotEmpty) c.breaker,
        };
        final any = [type, amps, maker, model].any((v) => v != null);
        return SheetFrame(
          title: 'Zaznaczone obwody: $circuits',
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(sheet),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: any
                  ? () => Navigator.pop(sheet, (
                      type: type,
                      amps: amps,
                      maker: maker,
                      model: model,
                    ))
                  : null,
              child: const Text('Ustaw'),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              chips(
                'Charakterystyka',
                [
                  for (final t in protectionTypes.entries)
                    if (t.key != 'inne') (t.key, t.value),
                ],
                type,
                (v) => type = v,
              ),
              chips(
                'Prąd [A]',
                [for (final a in ratings) (a, a)],
                amps == null ? null : formatNumber(amps),
                (v) => amps = v == null ? null : double.parse(v),
              ),
              chips(
                'Producent',
                [
                  for (final m in {
                    ...makers,
                    for (final c in known)
                      if (c.maker.isNotEmpty) c.maker,
                  })
                    (m, m),
                ],
                maker,
                (v) {
                  maker = v;
                  model = null;
                },
              ),
              if (models.isNotEmpty)
                chips(
                  'Model',
                  [for (final m in models) (m, m)],
                  model,
                  (v) => model = v,
                ),
            ],
          ),
        );
      },
    ),
  );
}
