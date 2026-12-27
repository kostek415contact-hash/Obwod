import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app.dart';
import '../../core/files.dart';
import '../../core/money.dart';
import '../../core/widgets.dart';
import '../clients/client_picker.dart';
import '../payments/payments_section.dart';
import '../photos/photos_screen.dart';
import '../pricelist/codes.dart';
import '../pricelist/pricelist.dart';
import '../sync/presence.dart';
import 'profit_section.dart';
import 'quote_pdf.dart';
import 'quote_signature.dart';
import 'quotes.dart';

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
    // nowa wycena pracownika jest szkicem i nie ma rabatu
    if (isWorker && !widget.app.quotes.all().any((x) => x.id == q.id)) {
      q.draft = true;
    }
    presence.start();
  }

  @override
  void dispose() {
    presence.stop();
    super.dispose();
  }

  bool get isWorker => widget.app.sync.isWorker;

  /// Zatwierdzonej wyceny pracownik już nie zmieni.
  bool get locked => isWorker && !q.draft;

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

  Future<void> addItems() async {
    final items = widget.app.prices.all();
    var query = '';
    var kind = ItemKind.labor;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          // ta sama pozycja w tej samej cenie to jeden wiersz wyceny
          Iterable<QuoteLine> same(PriceItem i) => q.lines.where(
            (l) =>
                l.kind == i.kind &&
                l.name == i.name &&
                l.price == i.price &&
                l.unit == i.unit,
          );
          void add(PriceItem i, [int count = 1]) {
            change(() {
              final found = same(i);
              if (found.isEmpty) {
                q.lines.add(QuoteLine.fromItem(i)..qty = count * 1000);
              } else {
                found.first.qty += count * 1000;
              }
            });
            setSheet(() {});
          }

          void remove(PriceItem i) {
            change(() {
              final line = same(i).first;
              if (line.qty <= 1000) {
                q.lines.remove(line);
              } else {
                line.qty -= 1000;
              }
            });
            setSheet(() {});
          }

          // szukanie przegląda cały cennik, bez niego widać wybraną część
          final list = items
              .where(
                (i) => query.isEmpty
                    ? i.kind == kind
                    : matches('${i.name} ${i.code}', query),
              )
              .toList();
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
                    if (found != null) add(found.item, found.pack);
                    return found != null;
                  },
                ),
                if (query.isEmpty)
                  SegmentedButton<ItemKind>(
                    segments: [
                      for (final k in ItemKind.values)
                        ButtonSegment(value: k, label: Text(k.label)),
                    ],
                    selected: {kind},
                    onSelectionChanged: (s) => setSheet(() => kind = s.first),
                  ),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Cennik jest pusty. Dodaj pozycje w zakładce Cennik.',
                    ),
                  ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final i in list)
                        ListTile(
                          title: Text(i.name),
                          subtitle: Text(
                            '${i.kind.label} · ${formatMoney(i.price)} / ${i.unit}',
                          ),
                          onTap: () => add(i),
                          trailing: QtyStepper(
                            qty: same(i).fold(0, (s, l) => s + l.qty),
                            onPlus: () => add(i),
                            onMinus: () => remove(i),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(
                    onPressed: () => Navigator.pop(c),
                    child: Text('Gotowe (pozycji: ${q.lines.length})'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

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

  Future<void> customDiscount() async {
    final v = await askFields(
      context,
      'Rabat na robociznę',
      {
        'Procent': q.discountPercent > 0 ? '${q.discountPercent}' : '',
        'albo kwota (zł)': '',
      },
      validate: (v) {
        final p = int.tryParse(v[0]);
        if (v[0].isNotEmpty && v[1].isNotEmpty) {
          return 'Wypełnij tylko jedno pole.';
        }
        if (v[0].isNotEmpty && (p == null || p < 0 || p > 100)) {
          return 'Procent od 0 do 100.';
        }
        if (v[1].isNotEmpty && parseMoney(v[1]) == null) return 'Błędna kwota.';
        return null;
      },
    );
    if (v == null || !mounted) return;
    change(() {
      q.discountPercent = int.tryParse(v[0]) ?? 0;
      q.discountAmount = parseMoney(v[1]) ?? 0;
    });
  }

  void reserve() {
    final r = widget.app.stock.reserveQuote(q, widget.app.prices.all());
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

  Future<void> pdf() async {
    final bytes = await buildQuotePdf(
      quote: q,
      client: widget.app.clients.byId(q.clientId),
      setting: widget.app.settings.get,
      regular: await rootBundle.load('assets/fonts/DejaVuSans.ttf'),
      bold: await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'),
    );
    if (!mounted) return;
    final d = DateTime.fromMillisecondsSinceEpoch(q.createdAt);
    await deliverFile(
      context,
      'Wycena-${d.year}-${d.month}-${d.day}-${q.id.substring(0, 6)}.pdf',
      bytes,
      'application/pdf',
    );
  }

  Future<void> remove() async {
    if (!await confirm(context, 'Usunąć tę wycenę?') || !mounted) return;
    widget.app.quotes.delete(q.id);
    Navigator.pop(context);
  }

  Widget line(QuoteLine l) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.name,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${formatMoney(l.price)} / ${l.unit}\n= ${formatMoney(l.value)}',
                ),
              ),
              IconButton.outlined(
                tooltip: 'Mniej',
                onPressed: l.qty > 1000
                    ? () => change(() => l.qty -= 1000)
                    : null,
                icon: const Icon(Icons.remove),
              ),
              TextButton(
                onPressed: () => editQty(l),
                child: Text(
                  formatQty(l.qty),
                  style: const TextStyle(fontSize: 18),
                ),
              ),
              IconButton.filled(
                tooltip: 'Więcej',
                onPressed: () => change(() => l.qty += 1000),
                icon: const Icon(Icons.add),
              ),
              IconButton(
                tooltip: 'Usuń pozycję',
                onPressed: () => change(() => q.lines.remove(l)),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget discountBar() => Wrap(
    spacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      const Text('Rabat na robociznę'),
      for (final p in [0, 5, 10])
        ChoiceChip(
          label: Text('$p%'),
          selected: q.discountAmount == 0 && q.discountPercent == p,
          onSelected: (_) => change(() {
            q.discountPercent = p;
            q.discountAmount = 0;
          }),
        ),
      ChoiceChip(
        label: Text(
          q.discountAmount > 0
              ? formatMoney(q.discountAmount)
              : [0, 5, 10].contains(q.discountPercent)
              ? 'Inny'
              : '${q.discountPercent}%',
        ),
        selected:
            q.discountAmount > 0 || ![0, 5, 10].contains(q.discountPercent),
        onSelected: (_) => customDiscount(),
      ),
    ],
  );

  /// Przy blokadzie listę nadal można przewijać.
  List<Widget> _lockable(List<Widget> children) =>
      locked ? [for (final c in children) IgnorePointer(child: c)] : children;

  @override
  Widget build(BuildContext context) {
    final client = widget.app.clients.byId(q.clientId);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wycena'),
        actions: [
          if (widget.app.clients.byId(q.clientId) case final client?)
            IconButton(
              icon: const Icon(Icons.photo_camera_outlined),
              tooltip: 'Zdjęcia klienta',
              onPressed: () => openPhotos(context, widget.app, client),
            ),
          if (!locked)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Usuń wycenę',
              onPressed: remove,
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: EditArea(
            presence,
            ListView(
              padding: const EdgeInsets.all(12),
              children: _lockable([
                if (q.draft)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.hourglass_top),
                      title: const Text('Szkic do zatwierdzenia'),
                      trailing: isWorker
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
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(client?.name ?? 'Wybierz klienta'),
                  onTap: chooseClient,
                ),
                TextFormField(
                  initialValue: q.title,
                  decoration: const InputDecoration(
                    labelText: 'Nazwa / adres zlecenia',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => change(() => q.title = v),
                ),
                const SizedBox(height: 8),
                for (final k in ItemKind.values)
                  if (q.lines.any((l) => l.kind == k)) ...[
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        '${k.label}: ${formatMoney(q.sum(k))}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    for (final l in q.lines.where((l) => l.kind == k)) line(l),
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
                        SnackBar(
                          content: Text('Na liście zakupów, pozycji: $n'),
                        ),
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
                      label: const Text('Zarezerwuj w magazynie'),
                    ),
                  ],
                ],
                const SizedBox(height: 16),
                if (!isWorker) ...[discountBar(), const SizedBox(height: 8)],
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('VAT'),
                    for (final v in [8, 23])
                      ChoiceChip(
                        label: Text('$v%'),
                        selected: q.vat == v,
                        onSelected: (_) => change(() => q.vat = v),
                      ),
                  ],
                ),
                // pracownik nie podpisuje z klientem szkicu ani zmian
                if (!isWorker) ...[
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
                  PaymentsSection(widget.app, q),
                  const SizedBox(height: 16),
                  ProfitSection(widget.app, q),
                ],
              ]),
            ),
          ),
        ),
      ),
      bottomNavigationBar: Material(
        color: const Color(0xFF17191C),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Netto ${formatMoney(q.net)}${q.discount > 0 ? ' (rabat ${formatMoney(q.discount)})' : ''}',
                        style: const TextStyle(color: Color(0xFFC4C9CF)),
                      ),
                      Text(
                        'Brutto ${formatMoney(q.gross)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFFC53D),
                    foregroundColor: const Color(0xFF17191C),
                    minimumSize: const Size(72, 52),
                  ),
                  // szkic pracownika nie trafia do klienta
                  onPressed: q.lines.isEmpty || (isWorker && q.draft)
                      ? null
                      : pdf,
                  child: const Text('PDF'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
