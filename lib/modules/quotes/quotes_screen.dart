import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import '../clients/client_screen.dart';
import 'quote_editor.dart';
import 'quotes.dart';

class QuotesScreen extends StatefulWidget {
  const QuotesScreen(this.app, {super.key});
  final AppData app;
  @override
  State<QuotesScreen> createState() => _QuotesScreenState();
}

class _QuotesScreenState extends State<QuotesScreen> {
  String query = '';

  Future<void> open(Quote q) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => QuoteEditor(widget.app, q)),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final q in widget.app.quotes.all())
        (
          quote: q,
          client: widget.app.clients.byId(q.clientId)?.name ?? 'Bez klienta',
        ),
    ].where((r) => matches('${r.client} ${r.quote.title}', query)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Wyceny')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => open(Quote()),
        icon: const Icon(Icons.add),
        label: const Text('Nowa wycena'),
      ),
      body: Column(
        children: [
          SearchField(
            hint: 'Klient lub nazwa…',
            onChanged: (v) => setState(() => query = v),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                for (final r in rows)
                  ListTile(
                    title: Text(r.client),
                    subtitle: Text(
                      '${formatDay(r.quote.createdAt)}  ${r.quote.title}\n'
                      '${formatMoney(r.quote.gross)} brutto'
                      '${r.quote.draft ? ' · szkic' : ''}',
                    ),
                    isThreeLine: true,
                    onTap: () => open(r.quote),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Usuń',
                      onPressed: () async {
                        if (!await confirm(
                          context,
                          'Usunąć wycenę (${r.client})?',
                        )) {
                          return;
                        }
                        widget.app.quotes.delete(r.quote.id);
                        if (mounted) setState(() {});
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
