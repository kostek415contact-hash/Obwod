import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/app.dart';
import '../../core/money.dart';
import '../../core/units.dart';
import '../../core/widgets.dart';
import '../pricelist/codes.dart';
import '../pricelist/pricelist.dart';
import '../scanner/scanner.dart';
import '../stock/restock.dart';
import '../stock/stock.dart';
import 'ocr.dart';
import 'purchase.dart';
import 'receipt_parser.dart';
import 'similar.dart';

/// Paragon albo faktura: odczyt, sprawdzenie i przyjęcie na magazyn.
class PurchaseScreen extends StatefulWidget {
  const PurchaseScreen(this.app, {super.key});
  final AppData app;
  @override
  State<PurchaseScreen> createState() => _PurchaseScreenState();
}

class _PurchaseScreenState extends State<PurchaseScreen> {
  final rows = <PurchaseRow>[];
  int? documentTotal;

  /// Paragon ma ceny brutto, faktura zwykle netto.
  bool gross = true;
  bool busy = false;

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void load(List<String> text) {
    final receipt = parseReceipt(text);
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

  int get sumOfRows =>
      rows.fold(0, (s, r) => s + (r.line.total ?? r.line.computed));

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
        if (mounted) load(text);
      }
    } catch (e) {
      if (mounted) message('Nie udało się odczytać zdjęcia: $e');
    }
    if (mounted) setState(() => busy = false);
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
    final again = alreadyReceived(widget.app, rows);
    if (!await confirm(
      context,
      [
        if (again)
          'Uwaga: te pozycje w tych ilościach były już przyjęte z zakupu. '
              'Czy to nie ten sam dokument?\n\n',
        'Przyjąć na magazyn pozycje: ${rows.length}?',
        if (otherUnit.isNotEmpty)
          '\n\nInna jednostka niż w cenniku, ilość nie będzie przeliczona:'
              '${otherUnit.join()}',
      ].join(),
    )) {
      return;
    }
    if (!mounted) return;
    receive(widget.app, rows, gross: gross);
    final count = rows.length;
    setState(rows.clear);
    message('Przyjęto na magazyn: $count.');
    Navigator.pop(context);
  }

  Widget card(PurchaseRow row, Map<String, Level> levels) {
    final theme = Theme.of(context);
    final line = row.line;
    final item = row.item;
    final level = item == null ? null : levels[item.id] ?? Level();
    final status = item != null
        ? '${level!.stock > 0 ? 'Jest w magazynie' : 'W cenniku, brak na stanie'}: '
              '${item.name} (${formatQty(level.stock)} ${item.unit})'
        : row.create
        ? 'Nowy materiał'
        : 'Są podobne pozycje, wybierz';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(line.name, style: theme.textTheme.titleSmall),
            Text(
              '${formatQty(line.qty)} ${line.unit} × '
              '${formatMoney(line.price)}'
              '${line.discount > 0 ? ' − rabat ${formatMoney(line.discount)}' : ''}'
              ' = '
              '${formatMoney(line.total ?? line.computed)}',
            ),
            if (!line.consistent)
              Text(
                'Sprawdź: ilość × cena to ${formatMoney(line.computed)}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            Text(
              status,
              style: TextStyle(
                color: row.decided
                    ? theme.colorScheme.primary
                    : theme.colorScheme.error,
              ),
            ),
            if (item != null && item.unit != line.unit)
              Text(
                'W cenniku jednostka to ${item.unit}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            for (final c in row.codes)
              Text('Kod: ${c.code}${c.pack > 1 ? ' (po ${c.pack})' : ''}'),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => choose(row),
                  child: const Text('Wybierz'),
                ),
                TextButton(
                  onPressed: () => edit(row),
                  child: const Text('Popraw'),
                ),
                if (canScan)
                  TextButton.icon(
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Kod'),
                    onPressed: () => scan(row),
                  ),
                TextButton(
                  onPressed: () => setState(() => rows.remove(row)),
                  child: const Text('Usuń'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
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
                for (final row in rows) card(row, levels),
                if (rows.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: FilledButton(
                      onPressed: save,
                      child: const Text('Przyjmij na magazyn'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
