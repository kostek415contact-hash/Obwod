import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:obwod/modules/purchases/ui/receipt_photos.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/modules/ai/data/ollama.dart';
import 'package:obwod/modules/ai/data/receipt.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/util/units.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/pricelist/data/codes.dart';
import 'package:obwod/modules/purchases/data/name_fix.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/scanner/ui/scanner.dart';
import 'package:obwod/modules/stock/data/restock.dart';
import 'package:obwod/modules/stock/data/stock.dart';
import 'package:obwod/modules/purchases/data/ocr.dart';
import 'package:obwod/modules/purchases/data/purchase.dart';
import 'package:obwod/modules/purchases/data/receipt_parser.dart';
import 'package:obwod/modules/purchases/data/similar.dart';
import 'package:obwod/modules/purchases/ui/purchase_row_card.dart';
import 'package:obwod/modules/purchases/ui/purchase_history.dart';
import 'package:obwod/modules/purchases/ui/live_scan_screen.dart';

/// Paragon albo faktura: odczyt, sprawdzenie i przyjęcie na magazyn.
class PurchaseScreen extends StatefulWidget {
  const PurchaseScreen(this.app, {super.key});
  final AppData app;
  @override
  State<PurchaseScreen> createState() => _PurchaseScreenState();
}

class _PurchaseScreenState extends State<PurchaseScreen> {
  final rows = <PurchaseRow>[];

  /// Zdjęcia, z których pochodzą pozycje, do porównania z odczytem.
  final photos = <String>[];
  int? documentTotal;

  /// Świadoma zgoda na drugie przyjęcie takiego samego dokumentu.
  bool anyway = false;

  bool get duplicate => alreadyReceived(
    widget.app,
    rows,
    gross: gross,
    documentTotal: documentTotal,
  );

  void clear() => setState(() {
    rows.clear();
    photos.clear();
    documentTotal = null;
    anyway = false;
    gross = true;
  });

  Future<void> remove(Purchase purchase) async {
    if (!await confirm(
      context,
      'Usunąć to przyjęcie? Stan magazynu zmniejszy się o przyjęte ilości. '
      'Materiały i ceny zakupu w cenniku zostają.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => removePurchase(widget.app, purchase));
    message('Usunięto przyjęcie.');
  }

  /// Paragon ma ceny brutto, faktura zwykle netto.
  bool gross = true;
  bool busy = false;

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void load(List<String> text) => add(parseReceipt(text));

  void add(Receipt receipt) {
    if (receipt.lines.isEmpty) {
      message(
        'Nie znalazłem pozycji. Zrób zdjęcie z bliska, na płasko i przy '
        'dobrym świetle.',
      );
      return;
    }
    final items = widget.app.prices.all();
    setState(() {
      documentTotal = receipt.total ?? documentTotal;
      for (final line in receipt.lines) {
        final row = PurchaseRow(line)..item = sureMatch(items, line);
        if (row.item == null) {
          final raw = line.name;
          line.name = fixName(raw, [for (final i in items) i.name]);
          if (line.name != raw) {
            row.read = raw;
            row.item = sureMatch(items, line);
          }
        }
        // nic podobnego w cenniku: od razu nowy materiał
        row.create = row.item == null && similarItems(items, line.name).isEmpty;
        rows.add(row);
      }
      // suma pasuje dopiero po doliczeniu VAT, więc ceny są netto
      final total = documentTotal;
      if (total != null && isNetSum(sumOfRows, total, rows.length)) {
        gross = false;
      }
    });
  }

  int get sumOfRows => sumOf(rows);

  Future<void> photo(ImageSource source) async {
    setState(() => busy = true);
    try {
      final f = await ImagePicker().pickImage(
        source: source,
        maxWidth: 3500,
        maxHeight: 3500,
        imageQuality: 92,
      );
      if (f != null) {
        final text = await readRows(f.path);
        if (mounted) {
          setState(() => photos.add(f.path));
          load(text);
        }
      }
    } catch (e) {
      if (mounted) message('Nie udało się odczytać zdjęcia: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  /// Zdjęcie czyta model na komputerze zamiast zwykłego rozpoznawania tekstu.
  Future<void> photoAi() async {
    final ai = Ollama.of(widget.app);
    if (!ai.ready) return message('Najpierw ustaw AI: Ustawienia → AI.');
    try {
      final f = await ImagePicker().pickImage(
        source: Platform.isAndroid ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2200,
        maxHeight: 2200,
        imageQuality: 92,
      );
      if (f == null || !mounted) return;
      setState(() => busy = true);
      final receipt = await receiptFromPhoto(ai, await f.readAsBytes());
      if (!mounted) return;
      setState(() => photos.add(f.path));
      add(receipt);
    } catch (e) {
      if (mounted) message('$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> live() async {
    final result = await Navigator.push<LiveResult>(
      context,
      MaterialPageRoute(builder: (_) => const LiveScanScreen()),
    );
    if (result == null || !mounted) return;
    final shot = result.photo;
    if (shot != null) setState(() => photos.add(shot));
    add(result.receipt);
  }

  Future<void> paste() async {
    final v = await askFields(context, 'Tekst z dokumentu', {
      'Wklej wiersze paragonu lub faktury': '',
    }, lines: 12);
    if (v != null && mounted) load(v[0].split('\n'));
  }

  Future<void> edit(PurchaseRow row) async {
    final line = row.line;
    final v = await askFields(
      context,
      'Popraw pozycję',
      {
        'Nazwa': line.name,
        'Ilość': formatQty(line.qty),
        'Jednostka': line.unit,
        'Cena z dokumentu (zł)': (line.price / 100).toStringAsFixed(2),
      },
      choices: const {2: units},
      validate: (v) {
        if (v[0].isEmpty) return 'Podaj nazwę.';
        if ((parseQty(v[1]) ?? 0) <= 0) return 'Podaj ilość.';
        if (parseMoney(v[3]) == null) return 'Błędna cena.';
        return null;
      },
    );
    if (v == null) return;
    setState(() {
      final changed =
          parseQty(v[1])! != line.qty || parseMoney(v[3])! != line.price;
      line
        ..name = v[0]
        ..qty = parseQty(v[1])!
        ..unit = v[2].isEmpty ? 'szt.' : v[2]
        ..price = parseMoney(v[3])!;
      if (changed) {
        line
          ..total = null
          ..discount = 0;
      }
    });
  }

  Future<void> choose(PurchaseRow row) async {
    final levels = stockLevels(widget.app);
    final materials = widget.app.prices
        .all()
        .where((i) => i.kind == ItemKind.material)
        .toList();
    final similar = similarItems(materials, row.line.name);
    var query = '';
    final picked = await showModalBottomSheet<(PriceItem?,)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          Widget tile(PriceItem i) => ListTile(
            title: Text(i.name),
            subtitle: Text((levels[i.id] ?? Level()).describe(i.unit)),
            onTap: () => Navigator.pop(c, (i,)),
          );
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
            child: Column(
              children: [
                SearchField(
                  hint: 'Szukaj w cenniku…',
                  onChanged: (v) => setSheet(() => query = v),
                ),
                ListTile(
                  leading: const Icon(Icons.add),
                  title: const Text('Nowy materiał'),
                  subtitle: Text(row.line.name),
                  onTap: () => Navigator.pop(c, (null as PriceItem?,)),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    children: [
                      if (query.isEmpty && similar.isNotEmpty) ...[
                        const ListTile(title: Text('Podobne')),
                        for (final i in similar) tile(i),
                        const Divider(),
                        const ListTile(title: Text('Wszystkie')),
                      ],
                      for (final i in materials)
                        if (matches('${i.name} ${i.code}', query)) tile(i),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      row.item = picked.$1;
      row.create = picked.$1 == null;
    });
  }

  Future<void> scan(PurchaseRow row) async {
    final code = await scanCode(context);
    if (code == null || !mounted) return;
    final found = findCode(widget.app.prices.all(), code);
    if (found != null) {
      setState(() {
        row.item = found.item;
        row.create = false;
      });
      message('Znany kod: ${found.item.name}');
      return;
    }
    final v = await askFields(
      context,
      'Nowy kod',
      {'Ile sztuk (metrów) w opakowaniu z tym kodem': '1'},
      validate: (v) =>
          (int.tryParse(v[0]) ?? 0) > 0 ? null : 'Podaj liczbę całkowitą.',
    );
    if (v == null || !mounted) return;
    setState(() => row.codes.add((code: code, pack: int.parse(v[0]))));
  }

  Future<void> save() async {
    final undecided = rows.where((r) => !r.decided).length;
    if (undecided > 0) {
      message('Wybierz materiał dla pozycji: $undecided.');
      return;
    }
    final otherUnit = [
      for (final r in rows)
        if (r.item != null && r.item!.unit != r.line.unit)
          '\n• ${r.item!.name}: ${r.line.unit} zamiast ${r.item!.unit}',
    ];
    if (!await confirm(
      context,
      [
        'Przyjąć na magazyn pozycje: ${rows.length}?',
        if (otherUnit.isNotEmpty)
          '\n\nInna jednostka niż w cenniku, ilość nie będzie przeliczona:'
              '${otherUnit.join()}',
      ].join(),
    )) {
      return;
    }
    if (!mounted) return;
    receive(widget.app, rows, gross: gross, documentTotal: documentTotal);
    final count = rows.length;
    setState(rows.clear);
    message('Przyjęto na magazyn: $count.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final levels = stockLevels(widget.app);
    final sum = sumOfRows;
    final total = documentTotal;
    final matching =
        total != null &&
        (total == sum || !gross && isNetSum(sum, total, rows.length));
    return PopScope(
      canPop: rows.isEmpty,
      onPopInvokedWithResult: (popped, _) async {
        if (popped) return;
        if (await confirm(context, 'Porzucić odczytane pozycje?') &&
            context.mounted) {
          setState(rows.clear);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Paragon / faktura')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (canReadPhotos) ...[
                      FilledButton.icon(
                        icon: const Icon(Icons.document_scanner),
                        label: const Text('Skanuj na żywo'),
                        onPressed: busy ? null : live,
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.photo_camera),
                        label: const Text('Zdjęcie'),
                        onPressed: busy
                            ? null
                            : () => photo(ImageSource.camera),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.image),
                        label: const Text('Z galerii'),
                        onPressed: busy
                            ? null
                            : () => photo(ImageSource.gallery),
                      ),
                    ],
                    OutlinedButton.icon(
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Zdjęcie (AI)'),
                      onPressed: busy ? null : photoAi,
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : paste,
                      child: const Text('Wklej tekst'),
                    ),
                  ],
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: LinearProgressIndicator(),
                  ),
                const SizedBox(height: 8),
                SegmentedButton(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Ceny brutto')),
                    ButtonSegment(value: false, label: Text('Ceny netto')),
                  ],
                  selected: {gross},
                  onSelectionChanged: (v) => setState(() => gross = v.first),
                ),
                if (photos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ReceiptPhotos(photos),
                  ),
                if (duplicate)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: CheckboxListTile(
                      value: anyway,
                      onChanged: (v) => setState(() => anyway = v!),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text(
                        'Ten dokument wygląda na już przyjęty',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: const Text(
                        'Zaznacz tylko, gdy to na pewno inny zakup.',
                      ),
                    ),
                  ),
                if (rows.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      [
                        'Pozycji: ${rows.length}, razem ${formatMoney(sum)}',
                        if (matching) 'zgadza się z sumą dokumentu',
                        if (total != null && !matching)
                          'na dokumencie ${formatMoney(total)}, różnica '
                              '${formatMoney(total - sum)}',
                      ].join(' · '),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: total != null && !matching
                            ? Theme.of(context).colorScheme.error
                            : null,
                      ),
                    ),
                  ),
                for (final row in rows)
                  PurchaseRowCard(
                    row,
                    levels,
                    onChoose: () => choose(row),
                    onEdit: () => edit(row),
                    onScan: () => scan(row),
                    onRemove: () => setState(() => rows.remove(row)),
                  ),
                if (rows.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: FilledButton(
                      onPressed: duplicate && !anyway ? null : save,
                      child: const Text('Przyjmij na magazyn'),
                    ),
                  ),
                if (rows.isNotEmpty || photos.isNotEmpty)
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Usuń ten odczyt'),
                    onPressed: clear,
                  ),
                if (rows.isEmpty) PurchaseHistory(widget.app, remove),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
