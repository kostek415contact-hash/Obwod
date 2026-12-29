import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';

/// Opisowe pola zasilania, które można przejąć z poprzedniego badania. Bez
/// Ze i Icc: to odczyty, a te bierze się tylko z pomiaru.
const _carried = ['uziom', 'zyly', 'u', 'f', 'typ', 'in', 'rcd', 'drugie'];

/// Zasilanie obiektu szybkimi wyborami; te same pola co w „Informacjach”.
class SupplySection extends StatelessWidget {
  const SupplySection(
    this.p, {
    required this.older,
    required this.change,
    super.key,
  });
  final Protocol p;
  final Iterable<Protocol> older;
  final void Function(VoidCallback) change;

  void put(String key, String? value) {
    if (value == null) {
      p.forms.remove('supply.$key');
    } else {
      p.forms['supply'] = '1';
      p.forms['supply.$key'] = value;
    }
  }

  Widget chips(String label, String key, Map<String, String> options) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final MapEntry(key: value, value: name) in options.entries)
                  ChoiceChip(
                    label: Text(name),
                    selected: p.forms['supply.$key'] == value,
                    onSelected: (on) =>
                        change(() => put(key, on ? value : null)),
                  ),
              ],
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final last = earlier(p, older).firstOrNull;
    return Section(
      'Zasilanie obiektu',
      action: last == null
          ? null
          : OutlinedButton(
              onPressed: () => change(() {
                p.network = last.network;
                for (final k in _carried) {
                  if (last.forms['supply.$k'] case final v?) put(k, v);
                }
              }),
              child: const Text('Jak ostatnio u tego klienta'),
            ),
      [
        const SizedBox(height: 6),
        const Text('Układ sieci (dla punktów bez własnego)'),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final n in networks)
              ChoiceChip(
                label: Text(n),
                selected: p.network == n,
                onSelected: (_) => change(() => p.network = n),
              ),
          ],
        ),
        chips('Zabezpieczenie przedlicznikowe', 'in', const {
          '16': '16 A',
          '20': '20 A',
          '25': '25 A',
          '32': '32 A',
        }),
        chips('Uziemienie', 'uziom', const {
          'dostawca energii': 'dostawca',
          'uziom odbiorcy': 'odbiorcy',
          'dostawca i odbiorca': 'oba',
        }),
      ],
    );
  }
}
