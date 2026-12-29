import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/signature.dart';
import 'package:obwod/modules/protocols/ui/signature.dart';

/// Podpis klienta pod protokołem: stan, podgląd i usuwanie.
class SignatureTile extends StatelessWidget {
  const SignatureTile(
    this.p, {
    required this.onSign,
    required this.onRemove,
    super.key,
  });
  final Protocol p;
  final VoidCallback onSign, onRemove;

  @override
  Widget build(BuildContext context) {
    final any = Signature.decode(p.signature);
    final valid = p.signed;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.draw_outlined),
          title: Text(
            valid != null
                ? 'Podpisał(a): ${valid.name}, ${valid.date}'
                : 'Podpis klienta',
          ),
          subtitle: any != null && valid == null
              ? Text(
                  'Protokół zmienił się po podpisie, podpisz ponownie.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                )
              : null,
          onTap: onSign,
          trailing: any == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Usuń podpis',
                  onPressed: () async {
                    if (!await confirm(context, 'Usunąć podpis klienta?')) {
                      return;
                    }
                    if (context.mounted) onRemove();
                  },
                ),
        ),
        if (valid != null)
          SizedBox(
            width: 240,
            height: 120,
            child: ColoredBox(
              color: Colors.white,
              child: CustomPaint(
                painter: SignaturePainter(valid.strokes, Colors.black),
              ),
            ),
          ),
      ],
    );
  }
}
