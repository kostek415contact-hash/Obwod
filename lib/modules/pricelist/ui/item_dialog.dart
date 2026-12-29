import 'package:flutter/material.dart';

import 'package:obwod/core/util/input.dart';
import 'package:obwod/core/ui/sheets.dart';
import 'package:obwod/core/util/money.dart';
import 'package:obwod/core/util/units.dart';
import 'package:obwod/modules/pricelist/data/markup.dart';
import 'package:obwod/modules/pricelist/data/pricelist.dart';
import 'package:obwod/modules/scanner/ui/scanner.dart';

/// Czym zamknięto okno pozycji (null to anulowanie).
enum ItemSaved { done, next, delete }

/// Domyślna stawka do podglądu ceny brutto; cennik trzyma ceny netto.
const _vat = 23;

/// Jednostki od razu pod ręką; pozostałe są w menu „inna”.
const _common = ['szt.', 'm', 'kpl.', 'godz.'];

/// Okno dodawania i edycji pozycji cennika. Po zatwierdzeniu wpisuje wartości
/// do [item]; zapis do bazy należy do wywołującego.
Future<ItemSaved?> showItemDialog(
  BuildContext context,
  PriceItem item, {
  required String markup,
  bool deletable = false,
}) => showSheet<ItemSaved>(
  context,
  (_) => _ItemDialog(item, markup, deletable),
  width: 620,
);

class _ItemDialog extends StatefulWidget {
  const _ItemDialog(this.item, this.markup, this.deletable);
  final bool deletable;
  final PriceItem item;
  final String markup;
  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final item = widget.item;
  late final material = item.kind == ItemKind.material;
  late final isNew = item.name.isEmpty;
  late String unit = item.unit;
  late final name = TextEditingController(text: item.name);
  late final buy = TextEditingController(text: moneyText(item.buyPrice));
  late final margin = TextEditingController(
    text: isNew ? widget.markup : markupText(item.buyPrice, item.price),
  );
  late final price = TextEditingController(
    text: item.price == 0 ? '' : moneyText(item.price),
  );
  late final gross = TextEditingController(text: _gross(price.text));
  late final code = TextEditingController(text: item.code);
  String? error;

  @override
  void dispose() {
    for (final c in [name, buy, margin, price, gross, code]) {
      c.dispose();
    }
    super.dispose();
  }

  String _gross(String net) {
    final n = parseMoney(net);
    return n == null ? '' : moneyText((n * (100 + _vat) / 100).round());
  }

  /// Zakup i narzut liczą cenę, a wpisana cena pokazuje narzut.
  void recount(int changed) {
    if (material) {
      final (m, p) = recalculate(changed, buy.text, margin.text, price.text);
      if (margin.text != m) margin.text = m;
      if (price.text != p) price.text = p;
    }
    gross.text = _gross(price.text);
  }

  void fromGross(String text) {
    final g = parseMoney(text);
    price.text = g == null ? '' : moneyText((g * 100 / (100 + _vat)).round());
    if (material) {
      margin.text = recalculate(2, buy.text, margin.text, price.text).$1;
    }
  }

  void submit(ItemSaved result) {
    final n = name.text.trim();
    final p = parseMoney(price.text.trim());
    final b = buy.text.trim();
    final e = n.isEmpty
        ? 'Podaj nazwę.'
        : material && b.isNotEmpty && parseMoney(b) == null
        ? 'Błędna cena zakupu.'
        : p == null
        ? 'Błędna cena sprzedaży.'
        : null;
    if (e != null) {
      setState(() => error = e);
      return;
    }
    item
      ..name = n
      ..unit = unit
      ..price = p!;
    if (material) {
      item
        ..buyPrice = parseMoney(b)
        ..code = code.text.trim();
    }
    Navigator.pop(context, result);
  }

  Future<void> scan() async {
    final found = await scanCode(context);
    if (found == null || !mounted) return;
    // jeden materiał może mieć wiele kodów
    final old = code.text.trim();
    code.text = old.isEmpty ? found : '$old; $found';
  }

  Widget field(
    String label,
    TextEditingController c, {
    bool number = false,
    bool money = false,
    bool autofocus = false,
    ValueChanged<String>? onChanged,
    Widget? suffixIcon,
  }) => TextField(
    controller: c,
    autofocus: autofocus,
    keyboardType: number || money
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    // w kodach autokorekta tylko przeszkadza
    autocorrect: c != code,
    textCapitalization: c == name
        ? TextCapitalization.sentences
        : TextCapitalization.none,
    inputFormatters: number || money ? decimalInput : null,
    style: money
        ? const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)
        : null,
    onChanged: onChanged,
    onSubmitted: (_) => submit(ItemSaved.done),
    decoration: InputDecoration(
      labelText: label,
      suffixText: money ? 'zł' : null,
      suffixIcon: suffixIcon,
    ),
  );

  Widget unitChips() {
    final shown = [..._common, if (!_common.contains(unit)) unit];
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final u in shown)
          ChoiceChip(
            label: Text(u),
            selected: u == unit,
            onSelected: (_) => setState(() => unit = u),
          ),
        PopupMenuButton<String>(
          tooltip: 'Inna jednostka',
          onSelected: (u) => setState(() => unit = u),
          itemBuilder: (_) => [
            for (final u in units)
              if (!shown.contains(u)) PopupMenuItem(value: u, child: Text(u)),
          ],
          child: const Padding(
            padding: EdgeInsets.all(8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [Text('inna'), Icon(Icons.arrow_drop_down)],
            ),
          ),
        ),
      ],
    );
  }

  Widget pair(Widget a, Widget b) => Row(
    children: [
      Expanded(child: a),
      const SizedBox(width: 12),
      Expanded(child: b),
    ],
  );

  Widget actions() {
    final cancel = OutlinedButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Anuluj'),
    );
    final next = OutlinedButton(
      onPressed: () => submit(ItemSaved.next),
      child: const Text('Zapisz i dodaj następną'),
    );
    final save = mainButton(context, 'Zapisz', () => submit(ItemSaved.done));
    return LayoutBuilder(
      builder: (_, box) {
        final narrow = box.maxWidth < 500;
        final row = Row(
          children: [
            Expanded(child: cancel),
            if (isNew && !narrow) ...[
              const SizedBox(width: 8),
              Expanded(flex: 2, child: next),
            ],
            const SizedBox(width: 8),
            Expanded(flex: 2, child: save),
          ],
        );
        if (!isNew || !narrow) return row;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [next, const SizedBox(height: 8), row],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final what = material ? 'materiał' : 'usługa';
    final title = isNew
        ? (material ? 'Nowy $what' : 'Nowa $what')
        : (material ? 'Materiał' : 'Usługa');
    const gap = SizedBox(height: 12);
    return SheetFrame(
      title: title,
      footer: actions(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          field('Nazwa', name, autofocus: isNew),
          gap,
          unitChips(),
          gap,
          if (material) ...[
            pair(
              field(
                'Zakup netto',
                buy,
                money: true,
                onChanged: (_) => recount(0),
              ),
              field(
                'Narzut (%)',
                margin,
                number: true,
                onChanged: (_) => recount(1),
              ),
            ),
            gap,
          ],
          pair(
            field(
              'Sprzedaż netto',
              price,
              money: true,
              onChanged: (_) => recount(2),
            ),
            field('Brutto $_vat%', gross, money: true, onChanged: fromGross),
          ),
          if (material) ...[
            gap,
            field(
              'Kody (oddziel ; , karton: kod*100)',
              code,
              suffixIcon: canScan
                  ? IconButton(
                      icon: const Icon(Icons.qr_code_scanner),
                      tooltip: 'Skanuj kod',
                      onPressed: scan,
                    )
                  : null,
            ),
          ],
          if (error != null) ...[
            gap,
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (widget.deletable)
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(context, ItemSaved.delete),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Usuń pozycję'),
            ),
        ],
      ),
    );
  }
}
