import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/modules/stock/data/stock.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/files.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/invoices/ui/invoice_screen.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/ui/client_picker.dart';
import 'package:obwod/modules/clients/ui/contact.dart';
import 'package:obwod/modules/payments/ui/payments_section.dart';
import 'package:obwod/modules/photos/ui/photos_screen.dart';
import 'package:obwod/modules/pricelist/ui/catalog_sheet.dart';
import 'package:obwod/modules/pricelist/data/codes.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/scanner/ui/scanner.dart';
import 'package:obwod/modules/sync/data/presence.dart';
import 'package:obwod/modules/quotes/ui/profit_section.dart';
import 'package:obwod/modules/quotes/pdf/quote_pdf.dart';
import 'package:obwod/modules/quotes/ui/quote_signature.dart';
import 'package:obwod/modules/quotes/data/quotes.dart';
import 'package:obwod/modules/quotes/ui/quote_line_card.dart';
import 'package:obwod/modules/quotes/ui/discount_bar.dart';
import 'package:obwod/modules/quotes/ui/quote_totals.dart';
import 'package:obwod/core/util/pdf_job.dart';
import 'package:obwod/core/ui/progress_dialog.dart';

/// Wycena zapisuje się sama po każdej zmianie.
class QuoteEditor extends StatefulWidget {
  const QuoteEditor(this.app, this.quote, {super.key});
  final AppData app;
  final Quote quote;
  @override
  State<QuoteEditor> createState() => _QuoteEditorState();
}

class _QuoteEditorState extends State<QuoteEditor> {
  Quote get q => widget.quote;
  late final presence = EditPresence(widget.app, 'quote', q.id);

  @override
  void initState() {
    super.initState();
    final fresh = !widget.app.quotes.all().any((x) => x.id == q.id);
    // nowa wycena pracownika jest szkicem i nie ma rabatu
    if (limited && fresh) q.draft = true;
    if (fresh && widget.app.settings.get('vat_exempt') == '1') q.vat = 0;
    presence.start();
  }

  @override
  void dispose() {
    presence.stop();
    super.dispose();
  }

  /// Może tylko szkice: bez rabatu, podpisu i zatwierdzania.
  bool get limited => !widget.app.access.can('quote.full');

  /// Zatwierdzonej wyceny pracownik już nie zmieni.
  bool get locked => !widget.app.access.edits('quote') || (limited && !q.draft);

  void change(VoidCallback f) {
    if (locked) return;
    setState(f);
    widget.app.quotes.save(q);
  }

  Future<void> chooseClient() async {
    final choice = await pickClient(
      context,
      widget.app,
      allowNone: q.clientId != null,
    );
    if (choice != null && mounted) {
      change(() => q.clientId = choice.client?.id);
    }
  }

  /// Ta sama pozycja w tej samej cenie to jeden wiersz wyceny.
  Iterable<QuoteLine> _same(PriceItem i) => q.lines.where(
    (l) =>
        l.kind == i.kind &&
        l.name == i.name &&
        l.price == i.price &&
        l.unit == i.unit,
  );

  void _addItem(PriceItem i, int count) => change(() {
    final found = _same(i);
    if (found.isEmpty) {
      q.lines.add(QuoteLine.fromItem(i)..qty = count * 1000);
    } else {
      found.first.qty += count * 1000;
    }
  });

  Future<void> addItems() => pickFromPriceList(
    context,
    items: widget.app.prices.all(),
    byKind: true,
    emptyText: 'Cennik jest pusty. Dodaj pozycje w zakładce Cennik.',
    subtitle: (i) => '${i.kind.label} · ${formatMoney(i.price)} / ${i.unit}',
    quantity: (i) => _same(i).fold(0, (s, l) => s + l.qty),
    add: _addItem,
    remove: (i) => change(() {
      final line = _same(i).first;
      if (line.qty <= 1000) {
        q.lines.remove(line);
      } else {
        line.qty -= 1000;
      }
    }),
    doneLabel: () => 'Gotowe (pozycji: ${q.lines.length})',
  );

  Future<void> editQty(QuoteLine l) async {
    final v = await askFields(
      context,
      l.name,
      {'Ilość (${l.unit})': formatQty(l.qty)},
      validate: (v) =>
          (parseQty(v[0]) ?? 0) > 0 ? null : 'Podaj ilość większą od zera.',
    );
    if (v != null && mounted) change(() => l.qty = parseQty(v[0])!);
  }

  /// Pozycje wyceny, które mają czynną rezerwację w magazynie.
  Set<String> get reserved {
    final moves = widget.app.stock.all();
    final byId = {for (final m in moves) m.id: m};
    bool active(StockMove m) =>
        m.qty > 0 &&
        levelOf(
              moves.where(
                (x) => x.itemId == m.itemId && x.clientId == m.clientId,
              ),
            ).reserved >
            0;
    return {
      for (final l in q.lines)
        if (byId['r${l.id}'] case final m? when active(m)) l.id,
    };
  }

  void reserve() {
    final r = widget.app.stock.reserveQuote(q, widget.app.prices.all());
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          [
            'Zarezerwowane pozycje: ${r.done}',
            if (r.unknown.isNotEmpty) 'brak w cenniku: ${r.unknown.join(', ')}',
          ].join(', '),
        ),
      ),
    );
  }

  Future<void> pdf({bool proForma = false}) async {
    final bytes = await withProgress(context, 'Tworzę PDF…', (report) async {
      final job = quotePdfJob(
        paid: paid,
        proForma: proForma,
        quote: q,
        client: widget.app.clients.byId(q.clientId),
        settings: {
          for (final k in documentSettings) k: widget.app.settings.get(k),
        },
        logo: await ProtocolFiles(
          widget.app.directory,
          widget.app.settings,
        ).logoBytes(),
        regular: await rootBundle.load('assets/fonts/DejaVuSans.ttf'),
        bold: await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'),
      );
      return inBackground(job, report);
    });
    if (bytes == null) return;
    if (!mounted) return;
    final d = DateTime.fromMillisecondsSinceEpoch(q.createdAt);
    await deliverFile(
      context,
      '${proForma ? 'ProForma' : 'Wycena'}-${d.year}-${d.month}-${d.day}-'
          '${q.id.substring(0, 6)}.pdf',
      bytes,
      'application/pdf',
    );
  }

  Future<void> invoice() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => InvoiceScreen(
          widget.app,
          q,
          paid: paid,
          proForma: () => pdf(proForma: true),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> remove() async {
    if (!await confirm(context, 'Usunąć tę wycenę?') || !mounted) return;
    widget.app.quotes.delete(q.id);
    Navigator.pop(context);
  }

  /// Kod z kartonu dodaje całe opakowanie.
  Future<void> scanItem() async {
    final code = await scanCode(context);
    if (code == null || !mounted) return;
    final found = findCode(widget.app.prices.all(), code);
    if (found == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Nie ma w cenniku kodu $code.')));
      return;
    }
    _addItem(found.item, found.pack);
  }

  /// Przy blokadzie listę nadal można przewijać.
  List<Widget> _lockable(List<Widget> children) =>
      locked ? [for (final c in children) IgnorePointer(child: c)] : children;

  /// Lewa kolumna na komputerze, góra ekranu na telefonie.
  List<Widget> content() {
    final client = widget.app.clients.byId(q.clientId);
    return [
      if (q.draft)
        Card(
          child: ListTile(
            leading: const Icon(Icons.hourglass_top),
            title: const Text('Szkic do zatwierdzenia'),
            trailing: limited
                ? null
                : FilledButton(
                    onPressed: () => change(() => q.draft = false),
                    child: const Text('Zatwierdź'),
                  ),
          ),
        )
      else if (locked)
        const Card(
          child: ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('Zatwierdzona, tylko do odczytu'),
          ),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          ActionChip(
            avatar: const Icon(Icons.person_outline),
            label: Text(client?.title ?? 'Wybierz klienta'),
            onPressed: chooseClient,
          ),
          if (client != null)
            ActionChip(
              avatar: const Icon(Icons.photo_camera_outlined),
              label: const Text('Zdjęcia'),
              onPressed: () => openPhotos(context, widget.app, client),
            ),
        ],
      ),
      if (client != null) ContactButtons(client),
      const SizedBox(height: 8),
      TextFormField(
        initialValue: q.title,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nazwa / adres zlecenia'),
        onChanged: (v) => change(() => q.title = v),
      ),
      for (final k in ItemKind.values)
        if (q.linesOf(k).isNotEmpty) ...[
          SectionLabel(k.label, value: formatMoney(q.sum(k))),
          for (final l in q.linesOf(k))
            QuoteLineCard(
              l,
              note: reserved.contains(l.id)
                  ? 'Zarezerwowane w magazynie'
                  : null,
              onRemove: () => change(() => q.lines.remove(l)),
              onStep: (by) => change(() => l.qty += by),
              onQty: () => editQty(l),
            ),
        ],
      if (q.costs.isNotEmpty) ...[
        SectionLabel('Koszty dodatkowe', value: formatMoney(q.extra)),
        for (final l in q.costs)
          Card(
            child: ListTile(
              title: Text(l.name),
              subtitle: Text(l.isDiscountedCost ? 'z rabatem' : 'bez rabatu'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatMoney(l.value),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  if (!limited)
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      tooltip: 'Usuń pozycję',
                      onPressed: () => change(() => q.lines.remove(l)),
                    ),
                ],
              ),
            ),
          ),
      ],
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: addItems,
        icon: const Icon(Icons.add),
        label: const Text('Dodaj z cennika'),
      ),
      if (q.lines.any((l) => l.kind == ItemKind.material)) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () {
            final n = widget.app.shopping.addQuote(q);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Na liście zakupów, pozycji: $n')),
            );
          },
          icon: const Icon(Icons.shopping_cart_outlined),
          label: const Text('Materiały na listę zakupów'),
        ),
        if (q.clientId != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: reserve,
            icon: const Icon(Icons.warehouse_outlined),
            label: Text(
              q.lines
                      .where((l) => l.kind == ItemKind.material)
                      .every((l) => reserved.contains(l.id))
                  ? 'Zarezerwowane ✓ (zarezerwuj ponownie)'
                  : 'Zarezerwuj w magazynie',
            ),
          ),
        ],
      ],
    ];
  }

  /// Rozliczenie: prawa kolumna na komputerze.
  List<Widget> summary() => [
    if (!limited) ...[
      DiscountBar(q, change: change),
      const SizedBox(height: 8),
    ],
    Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('VAT'),
        for (final v in [23, 8, 0])
          ChoiceChip(
            label: Text(v == 0 ? 'zw.' : '$v%'),
            selected: q.vat == v,
            onSelected: (_) => change(() => q.vat = v),
          ),
      ],
    ),
    // pracownik nie podpisuje z klientem szkicu ani zmian
    if (!limited) ...[
      const SizedBox(height: 8),
      QuoteSignature(
        widget.app,
        q,
        onChanged: (v) {
          if (mounted) change(() => q.signature = v);
        },
      ),
    ],
    if (seesMoney(widget.app)) ...[
      const SizedBox(height: 16),
      PaymentsSection(widget.app, q, onChanged: () => setState(() {})),
      const SizedBox(height: 16),
      ProfitSection(widget.app, q, change: change),
    ],
  ];

  Widget column(List<Widget> children) => ListView(
    padding: const EdgeInsets.all(12),
    children: _lockable(children),
  );

  int get paid => seesMoney(widget.app) ? widget.app.payments.paid(q.id) : 0;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wycena'),
        actions: [
          if (!locked && widget.app.access.deletes('quote'))
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Usuń wycenę',
              onPressed: remove,
            ),
        ],
      ),
      body: Narrow(
        width: wide ? 1600 : 760,
        child: EditArea(
          presence,
          wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: column(content())),
                    SizedBox(width: 400, child: column(summary())),
                  ],
                )
              : column([
                  ...content(),
                  const SizedBox(height: 16),
                  ...summary(),
                ]),
        ),
      ),
      bottomNavigationBar: ActionBar(header: QuoteTotals(q, paid: paid), [
        if (!locked) BarAction('+ Dodaj', addItems, accent: true),
        if (!locked && canScan) BarAction('Skanuj', scanItem),
        if (!limited && seesMoney(widget.app))
          BarAction(
            q.invoice.isEmpty ? 'Faktura' : 'Faktura ✓',
            q.lines.isEmpty ? null : invoice,
          ),
        // szkic pracownika nie trafia do klienta
        BarAction(
          'PDF',
          q.lines.isEmpty || (limited && q.draft) ? null : () => pdf(),
          accent: locked,
        ),
      ]),
    );
  }
}
