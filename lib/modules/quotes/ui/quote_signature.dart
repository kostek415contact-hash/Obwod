import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/legal.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/signature.dart';
import 'package:obwod/modules/protocols/ui/signature.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Akceptacja wyceny podpisem klienta.
class QuoteSignature extends StatelessWidget {
  const QuoteSignature(
    this.app,
    this.quote, {
    super.key,
    required this.onChanged,
  });
  final AppData app;
  final Quote quote;

  /// Nowy zapis podpisu, pusty po usunięciu.
  final ValueChanged<String> onChanged;

  Future<void> sign(BuildContext context) async {
    final result = await Navigator.push<Signature>(
      context,
      MaterialPageRoute(
        builder: (_) => SignatureScreen(
          name: app.clients.byId(quote.clientId)?.name ?? '',
          print: quote.fingerprint,
          administrator: [
            app.settings.get('company'),
            app.settings.get('address'),
          ].where((s) => s.isNotEmpty).join(', '),
          statement:
              'Akceptuję wycenę na kwotę ${formatMoney(quote.gross)} brutto.',
          scope: quoteSignatureScope,
          purpose: 'akceptacji wyceny',
        ),
      ),
    );
    if (result != null) onChanged(result.encode());
  }

  @override
  Widget build(BuildContext context) {
    final any = Signature.decode(quote.signature);
    final valid = quote.signed;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.draw_outlined),
          title: Text(
            valid != null
                ? 'Zaakceptował(a): ${valid.name}, ${valid.date}'
                : 'Podpis klienta pod wyceną',
          ),
          subtitle: any != null && valid == null
              ? Text(
                  'Wycena zmieniła się po podpisie, podpisz ponownie.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                )
              : null,
          enabled: quote.lines.isNotEmpty,
          onTap: () => sign(context),
          trailing: any == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Usuń podpis',
                  onPressed: () async {
                    if (await confirm(context, 'Usunąć podpis klienta?')) {
                      onChanged('');
                    }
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
