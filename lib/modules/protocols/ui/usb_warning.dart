import 'package:flutter/material.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/gaps.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

const usbWarning =
    'Odczyt z miernika nie został sprawdzony na prawdziwym urządzeniu. '
    'Porównaj KAŻDY wynik z ekranem miernika, zwłaszcza RCD. '
    'Program czyta tylko bank 1: pomiarów z innych banków tu nie ma.';

/// Okno zaraz po odczycie; zamyka je tylko przycisk.
Future<void> showUsbWarning(BuildContext context) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      backgroundColor: colors.errorContainer,
      icon: Icon(Icons.warning_amber_rounded, size: 56, color: colors.error),
      title: const Text('SPRAWDŹ WYNIKI'),
      content: SizedBox(
        width: 420,
        child: Text(
          usbWarning,
          style: TextStyle(fontSize: 16, color: colors.onErrorContainer),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Rozumiem, sprawdzę'),
        ),
      ],
    );
  },
);

/// Czerwony pasek nad pomiarami, dopóki wyniki nie zostaną potwierdzone.
class UsbCheckBanner extends StatelessWidget {
  const UsbCheckBanner(this.protocol, {super.key, required this.change});

  final Protocol protocol;
  final void Function([VoidCallback?]) change;

  @override
  Widget build(BuildContext context) {
    if (!protocol.forms.containsKey(usbCheckKey)) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        border: Border.all(color: colors.error, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.warning_amber_rounded, color: colors.error, size: 32),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Text(
              usbWarning,
              style: TextStyle(
                color: colors.onErrorContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          OutlinedButton(
            onPressed: () async {
              if (await confirm(
                context,
                'Porównałeś wszystkie wyniki z miernikiem?',
              )) {
                change(() => protocol.forms.remove(usbCheckKey));
              }
            },
            child: const Text('Sprawdziłem'),
          ),
        ],
      ),
    );
  }
}
