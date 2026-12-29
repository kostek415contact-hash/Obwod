import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/invoices/data/invoice.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

/// Dane do przepisania w programie do faktur (np. w aplikacji KSeF).
/// Dotknięcie pola kopiuje je do schowka.
class InvoiceScreen extends StatefulWidget {
  const InvoiceScreen(
    this.app,
    this.quote, {
    super.key,
    required this.proForma,
    this.paid = 0,
  });
  final AppData app;
  final Quote quote;
  final VoidCallback proForma;
  final int paid;
  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  Quote get q => widget.quote;
  late final number = TextEditingController(text: q.invoice);

  @override
  void dispose() {
    number.dispose();
    super.dispose();
  }

  Future<void> copy(String what, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Skopiowano: $what')));
  }

  Widget value(String label, String text, {String? copied}) => ListTile(
    dense: true,
    title: Text(text.isEmpty ? '—' : text),
    subtitle: Text(label),
    trailing: text.isEmpty ? null : const Icon(Icons.copy, size: 18),
    onTap: text.isEmpty ? null : () => copy(label, copied ?? text),
  );

  /// Krótka wartość w wierszu pozycji; na wąskim ekranie przechodzi niżej.
  Widget cell(String label, String text, double width) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: () => copy(label, text),
    child: SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(text)),
                const SizedBox(width: 6),
                const Icon(Icons.copy, size: 14),
              ],
            ),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ),
  );

  Widget title(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  List<String> buyer(Client? c) => [
    if (c != null)
      for (final s in [c.name, if (c.company) 'NIP ${c.nip}', c.fullAddress])
        if (s.trim().isNotEmpty) s,
  ];

  @override
  Widget build(BuildContext context) {
    final client = widget.app.clients.byId(q.clientId);
    final rows = invoiceRows(q);
    final muted = Palette.of(context).muted;
    final company = client?.company ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Dane do faktury')),
      body: Narrow(
        width: 760,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Text(
              company
                  ? 'Faktura dla firmy musi przejść przez KSeF. Wystaw ją w '
                        'aplikacji KSeF i wpisz tu numer.'
                  : 'Obwód nie wystawia faktury. Przepisz dane do programu do '
                        'faktur i wpisz tu numer.',
              style: TextStyle(color: muted),
            ),
            title('Nabywca'),
            if (client == null)
              const Text('Wycena nie ma klienta. Wybierz go w wycenie.')
            else
              Card(
                child: Column(
                  children: [
                    value('Nazwa', client.name),
                    if (company) value('NIP', client.nip),
                    value('Adres', client.fullAddress),
                  ],
                ),
              ),
            title('Pozycje (ceny netto)'),
            for (final (i, r) in rows.indexed)
              Card(
                child: Column(
                  children: [
                    value('Nazwa ${i + 1}', r.name),
                    Container(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      width: double.infinity,
                      child: LayoutBuilder(
                        builder: (context, size) {
                          final width = size.maxWidth >= 4 * 104
                              ? 104.0
                              : size.maxWidth / 2;
                          return Wrap(
                            children: [
                              cell(
                                'Ilość (${r.unit})',
                                formatQty(r.qty),
                                width,
                              ),
                              cell('Cena', plainMoney(r.price), width),
                              if (r.discount > 0)
                                cell('Rabat', plainMoney(r.discount), width),
                              cell('Netto', plainMoney(r.net), width),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            title('Razem'),
            Card(
              child: Column(
                children: [
                  value('Netto', plainMoney(q.net)),
                  value('VAT ${q.vatLabel}', plainMoney(q.vatValue)),
                  value('Brutto', plainMoney(q.gross)),
                  if (widget.paid > 0)
                    value('Już wpłacono', plainMoney(widget.paid)),
                  if (q.vat == 0)
                    value(
                      'Podstawa zwolnienia',
                      widget.app.settings.get('vat_basis'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () =>
                  copy('całość', invoiceText(quote: q, buyer: buyer(client))),
              icon: const Icon(Icons.copy_all),
              label: const Text('Kopiuj wszystko'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: widget.proForma,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Pro forma (PDF)'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: number,
              enabled: widget.app.access.edits('quote'),
              decoration: const InputDecoration(
                labelText: 'Numer wystawionej faktury (lub numer KSeF)',
              ),
              onChanged: (v) {
                q.invoice = v.trim();
                widget.app.quotes.save(q);
              },
            ),
          ],
        ),
      ),
    );
  }
}
