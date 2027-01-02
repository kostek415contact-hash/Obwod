part of 'rcd_tree_view.dart';

/// Wpisywanie odczytów wprost w wierszach drzewa.
extension _Cells on _RcdTreeViewState {
  FocusNode _focus(String id, int column) =>
      nodes.putIfAbsent((id, column), () {
        final node = FocusNode(debugLabel: 'odczyt $column $id');
        // przy „Tylko braki” wiersz nie znika spod palców
        node.addListener(() {
          if (!mounted) return;
          if (node.hasFocus) {
            editing = id;
          } else if (editing == id) {
            editing = null;
          }
        });
        return node;
      });

  Widget _cell(
    Circuit c,
    int column, {
    required String label,
    required String value,
    required void Function(String) set,
    String? hint,
    List<TextInputFormatter>? formatters,
    TextInputType? keyboard,
    VoidCallback? fill,
  }) {
    final column_ = order[column];
    column_.add(c.id);
    return InlineCell(
      key: ValueKey(('odczyt', column, c.id)),
      label: label,
      value: value,
      hint: hint,
      focus: _focus(c.id, column),
      formatters: formatters ?? decimalInput,
      keyboard:
          keyboard ?? const TextInputType.numberWithOptions(decimal: true),
      fill: fill,
      next: () {
        final at = column_.indexOf(c.id);
        if (at >= 0 && at + 1 < column_.length) {
          _focus(column_[at + 1], column).requestFocus();
        } else {
          _focus(c.id, column).unfocus();
        }
      },
      onChanged: (v) {
        widget.typed(() => set(v));
        // panel z boku ma pokazać to, co wpisano na liście
        update(() => revision++);
      },
    );
  }

  Widget zsCell(Circuit c) => _cell(
    c,
    0,
    label: 'Zs',
    value: formatNumber(c.zs, 3),
    set: (v) {
      c.zs = parseNumber(v);
      if (c.zs != null) c.noLoop = false;
    },
  );

  Widget peCell(Circuit c) => _cell(
    c,
    2,
    label: 'PE',
    value: formatNumber(c.pe, 3),
    set: (v) => c.pe = parseNumber(v),
  );

  /// Izolacja obwodu: para z PE; reszta par w panelu albo jednym kliknięciem.
  Widget isoCell(Circuit c) {
    final pairs = isolationPairs(c.phases, p.networkOf(c), pen: c.pen);
    final main = pairs.firstWhere(
      (n) => n != 'N-PE' && (n.endsWith('-PE') || n.endsWith('-PEN')),
      orElse: () => pairs.last,
    );
    // stary zapis z miernika: jedna wartość bez par
    final single = c.iso.isEmpty && c.riso != null;
    final value = single ? formatNumber(c.riso, 3) : c.iso[main] ?? '';
    final empty =
        !single && value.isNotEmpty && !pairs.every(c.iso.containsKey);
    return _cell(
      c,
      1,
      label: 'Riso',
      hint: 'Riso: brak',
      value: value,
      // wynik bywa „>999”, a na klawiaturze liczbowej nie ma znaku „>”
      keyboard: TextInputType.visiblePassword,
      formatters: insulationInput,
      fill: !empty
          ? null
          : () => widget.change(() {
              for (final n in pairs) {
                c.iso.putIfAbsent(n, () => value);
              }
              revision++;
            }),
      set: (v) {
        if (single) {
          c.riso = parseInsulation(v);
          return;
        }
        if (v.trim().isEmpty) {
          c.iso.remove(main);
          return;
        }
        c.iso[main] = v.trim();
        c.isoShared = false;
        if (c.symbol.isEmpty) c.symbol = nextSymbol(p.circuits);
      },
    );
  }
}
