import 'package:flutter/material.dart';

import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/quotes/ui/quote_editor.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';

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

  Future<void> remove(Quote q, String client) async {
    if (!await confirm(context, 'Usunąć wycenę ($client)?')) return;
    widget.app.quotes.delete(q.id);
    if (mounted) setState(() {});
  }

  static String state(Quote q) => q.draft
      ? 'szkic'
      : q.signed != null
      ? 'podpisana'
      : '';

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= tableFrom;
    final columns = [
      column('Data', width: 110),
      column('Klient', flex: 2),
      column('Nazwa / adres', flex: 3),
      column('Stan', width: 120),
      column('Brutto', width: 140),
    ];
    final names = widget.app.clients.names();
    final rows = [
      for (final q in widget.app.quotes.all())
        (quote: q, client: names[q.clientId] ?? 'Bez klienta'),
    ].where((r) => matches('${r.client} ${r.quote.title}', query)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Wyceny')),
      bottomNavigationBar: !widget.app.access.edits('quote')
          ? null
          : ActionBar([
              BarAction('Nowa wycena', () => open(Quote()), accent: true),
            ]),
      body: Column(
        children: [
          SearchField(
            hint: 'Klient lub nazwa…',
            onChanged: (v) => setState(() => query = v),
          ),
          Expanded(
            child: AppearList(
              padding: const EdgeInsets.only(bottom: 88),
              header: [if (wide) TableLine(columns)],
              count: rows.length,
              item: (context, n) {
                final r = rows[n];
                if (wide) {
                  return TableLine(
                    columns,
                    onTap: () => open(r.quote),
                    end: !widget.app.access.deletes('quote')
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Usuń',
                            onPressed: () => remove(r.quote, r.client),
                          ),
                    cells: [
                      Text(formatDay(r.quote.createdAt)),
                      Text(r.client),
                      Text(r.quote.title),
                      Text(state(r.quote)),
                      Text(formatMoney(r.quote.gross)),
                    ],
                  );
                }
                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: ListTile(
                    title: Text(
                      r.quote.title.isEmpty ? r.client : r.quote.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      '${r.client} · ${formatDay(r.quote.createdAt)}\n'
                      '${formatMoney(r.quote.gross)} brutto'
                      '${r.quote.draft
                          ? ' · szkic'
                          : r.quote.signed != null
                          ? ' · podpisana'
                          : ''}',
                    ),
                    isThreeLine: true,
                    onTap: () => open(r.quote),
                    trailing: !widget.app.access.deletes('quote')
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Usuń',
                            onPressed: () => remove(r.quote, r.client),
                          ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
