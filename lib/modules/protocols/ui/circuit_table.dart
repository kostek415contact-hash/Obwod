import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/gaps.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/ui/table_input.dart';
import 'package:obwod/modules/protocols/ui/point_panel.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';

part 'circuit_table_columns.dart';

/// Badanie, którego kolumny pokazuje tabela i którego ocenę widać przy punkcie.
enum Test {
  loop('Pętla zwarcia'),
  rcd('RCD'),
  insulation('Izolacja'),
  continuity('Ciągłość');

  const Test(this.label);
  final String label;

  /// null, gdy badanie nie dotyczy punktu (brak RCD).
  Verdict? verdict(Protocol p, Circuit c) {
    final a = p.assessCircuit(c);
    return switch (this) {
      Test.loop => c.noLoop && c.zs == null ? null : a.loop,
      Test.rcd => a.rcd,
      Test.insulation => a.insulation,
      Test.continuity =>
        c.pe == null ? Verdict.incomplete : a.continuity ?? Verdict.ok,
    };
  }
}

typedef _Column = ({String title, double width, Widget Function(Circuit) cell});

/// Tabela do wpisywania na dużym ekranie; każda zmiana zapisuje się od razu.
class CircuitTable extends StatelessWidget {
  const CircuitTable(
    this.p,
    this.groups,
    this.test, {
    required this.numbers,
    required this.selected,
    required this.onSelect,
    required this.change,
    this.typed,
    required this.onEdit,
    required this.onDuplicate,
    required this.onRemove,
    this.own = const {},
    this.sheet = false,
    this.marked,
    this.onMark,
    this.onDropped,
    this.menu,
    this.addRow,
    this.onHere,
    this.onRename,
    super.key,
  });

  /// Arkusz: wszystkie pomiary punktu w jednym wierszu.
  final bool sheet;

  /// Własne zabezpieczenia do listy rodzajów.
  final Map<String, double> own;
  final Protocol p;
  final List<CircuitGroup> groups;
  final Test test;

  /// Numer punktu w całym protokole, według [Circuit.id].
  final Map<String, int> numbers;

  /// Zaznaczony punkt: ten, w którym stoi kursor.
  final String? selected;
  final void Function(Circuit) onSelect;
  final void Function(VoidCallback) change;

  /// Zmiana z pisania w polu: można ją zapisać od razu, a ekran odświeżyć
  /// dopiero po przerwie. Bez tego działa jak [change].
  final void Function(VoidCallback)? typed;
  final void Function(Circuit) onEdit, onDuplicate, onRemove;

  /// Punkty zaznaczone do połączenia; null, gdy się nie zaznacza.
  final Set<String>? marked;
  final void Function(Circuit)? onMark;

  /// Wiersz przeciągnięty za numer na inny: (przeciągnięty, cel).
  final void Function(Circuit from, Circuit to)? onDropped;

  /// Działania spod prawego przycisku i ⋮; bez tego trzy podstawowe.
  final List<(String, VoidCallback?)> Function(Circuit)? menu;

  /// Pole nowego punktu pod grupą; null, gdy ta grupa go nie ma.
  final Widget? Function(CircuitGroup)? addRow;

  /// Przyciski przy nagłówku pomieszczenia.
  final void Function(CircuitGroup)? onHere, onRename;

  List<(String, VoidCallback?)> _menuOf(Circuit c) =>
      menu?.call(c) ??
      [
        ('Wszystkie pola', () => onEdit(c)),
        ('Powiel bez wyników', () => onDuplicate(c)),
        ('Usuń punkt', () => onRemove(c)),
      ];

  Future<void> _showMenu(BuildContext context, Circuit c, Offset at) async {
    final screen = MediaQuery.sizeOf(context);
    onSelect(c);
    final picked = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(
        at.dx,
        at.dy,
        screen.width - at.dx,
        screen.height - at.dy,
      ),
      items: [
        for (final (label, action) in _menuOf(c))
          PopupMenuItem(
            value: action,
            enabled: action != null,
            child: Text(label),
          ),
      ],
    );
    picked?.call();
  }

  /// Przycisk w wierszu, który otwiera okienko wyłącznika i RCD.
  Widget _pick(Circuit c, String label, {bool rcd = false}) => Builder(
    builder: (context) => OutlinedButton(
      onPressed: () {
        onSelect(c);
        showPointPanel(
          context,
          p,
          c,
          change,
          onMore: () => onEdit(c),
          rcd: rcd,
          at: boxOf(context),
        );
      },
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        textStyle: Theme.of(context).textTheme.bodyMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );

  /// Ostatnie naciśnięcie wiersza, do rozpoznania podwójnego kliknięcia.
  static (String, Duration, Offset)? _pressed;

  /// Słucha samych naciśnięć, więc działa też nad polami do wpisywania i nie
  /// opóźnia pojedynczego kliknięcia.
  void _press(Circuit c, PointerDownEvent e) {
    if (e.buttons != kPrimaryButton) return;
    // z Ctrl klik zaznacza do połączenia; przy zaznaczaniu nie otwiera pól
    if (HardwareKeyboard.instance.isControlPressed) {
      onMark?.call(c);
      return;
    }
    if (marked != null) return;
    final last = _pressed;
    _pressed = (c.id, e.timeStamp, e.position);
    if (last != null &&
        last.$1 == c.id &&
        e.timeStamp - last.$2 < kDoubleTapTimeout &&
        (e.position - last.$3).distance < kDoubleTapSlop) {
      _pressed = null;
      onEdit(c);
    }
  }

  static const _dense = InputDecoration(
    isDense: true,
    filled: false,
    contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 9),
    border: OutlineInputBorder(),
  );

  /// Kratka arkusza: bez ramki, a ta z kursorem obwiedziona na żółto.
  static const _flat = InputDecoration(
    isDense: true,
    filled: false,
    contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 9),
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(4)),
      borderSide: BorderSide(color: Color(0xFFFFC43D), width: 2),
    ),
  );

  Circuit? _isoSource(Circuit c) => p.circuits
      .where((o) => !o.isoShared && c.symbol.isNotEmpty && o.symbol == c.symbol)
      .firstOrNull;

  /// „z RCD2”: czas i prąd są w wierszu tego badania.
  Widget _fromRcd(Circuit? source) => Center(
    child: Text(
      source == null ? '—' : 'z RCD${rcdNumbers(p.circuits)[source.id]}',
    ),
  );

  /// Kolumny arkusza.
  List<_Column> _sheetColumns(Set<String> pairs) => [
    (
      title: 'Badany punkt',
      width: 164,
      cell: (c) => _input(c, 'name', c.name, (v) => c.name = v),
    ),
    (
      title: 'Zab.',
      width: 76,
      // wiersz z samym badaniem RCD nie ma wyłącznika
      cell: (c) => rcdOnly(c) ? const SizedBox() : _pick(c, breakerLabel(c)),
    ),
    (title: 'RCD', width: 176, cell: (c) => _pick(c, rcdCell(p, c), rcd: true)),
    (
      title: 'Zs [Ω]',
      width: 76,
      cell: (c) => _number(
        c,
        'zs',
        c.zs,
        (v) => c.zs = v,
        bad: p.assessCircuit(c).loop == Verdict.fail,
      ),
    ),
    (
      title: 'Ik [A]',
      width: 52,
      cell: (c) => Text(formatNumber(c.shortCurrent(p.u0), 0)),
    ),
    (
      title: 't [ms]',
      width: 68,
      cell: (c) => c.testsRcd
          ? _number(
              c,
              'time',
              c.rcdTime,
              (v) => c.rcdTime = v,
              hint: _Columns._fiveTimes(c),
            )
          : _fromRcd(rcdSource(p.circuits, c)),
    ),
    (
      title: 'IΔ [mA]',
      width: 68,
      cell: (c) =>
          _tested(c, () => _number(c, 'trip', c.rcdTrip, (v) => c.rcdTrip = v)),
    ),
    for (final pair in pairs)
      (
        title: pair,
        width: 68,
        cell: (c) =>
            !isolationPairs(c.phases, p.networkOf(c), pen: c.pen).contains(pair)
            ? const Center(child: Text('—'))
            : c.isoShared || (rcdOnly(c) && c.iso.isEmpty)
            ? _elsewhere(c.isoShared ? _isoSource(c) : null)
            : _input(
                c,
                pair,
                c.iso[pair] ?? '',
                (v) => v.isEmpty ? c.iso.remove(pair) : c.iso[pair] = v,
                keyboard: TextInputType.visiblePassword,
                insulation: true,
              ),
      ),
    (
      title: 'R PE [Ω]',
      width: 68,
      cell: (c) => _number(c, 'pe', c.pe, (v) => c.pe = v),
    ),
    (
      title: 'Ocena',
      width: 130,
      cell: (c) {
        final a = p.assessCircuit(c);
        final text = switch (a.verdict) {
          Verdict.ok => '✓ dobra',
          Verdict.fail => '✕ ${a.problems.join(', ')}',
          Verdict.incomplete => switch (missingReadings(p, c)) {
            [] => 'brak pomiaru',
            final missing => 'brak: ${missing.join(', ')}',
          },
        };
        // ocena pojawia się płynnie po wpisaniu wyniku
        return Align(
          alignment: Alignment.centerLeft,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              text,
              key: ValueKey(text),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: a.verdict == Verdict.incomplete
                    ? null
                    : verdictColor(a.verdict),
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
        );
      },
    ),
  ];

  /// Nazwa i kolor paska nad kolumnami jednego badania.
  static (String, Color)? _band(String column) => switch (column) {
    'Zs [Ω]' || 'Ik [A]' => ('Pętla zwarcia', const Color(0xFFFFC43D)),
    't [ms]' || 'IΔ [mA]' => ('RCD', const Color(0xFF14559E)),
    'R PE [Ω]' => ('PE', const Color(0xFF55595F)),
    'Badany punkt' || 'Zab.' || 'RCD' || 'Ocena' => null,
    _ => ('Izolacja', const Color(0xFF1B7F3A)),
  };

  /// Kratka zaznaczania i numer punktu.
  static const _lead = 60.0;

  Widget _position(BuildContext context, Circuit c) {
    final number = Center(child: Text('${numbers[c.id]}'));
    if (onDropped == null) return number;
    return Tooltip(
      message: 'Przeciągnij na inny wiersz, aby połączyć',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Draggable<Circuit>(
          data: c,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Text(c.name.isEmpty ? 'Punkt ${numbers[c.id]}' : c.name),
            ),
          ),
          child: SizedBox(width: 28, height: 36, child: number),
        ),
      ),
    );
  }

  Widget _bands(List<_Column> columns) {
    final spans = <((String, Color)?, double)>[];
    for (final c in columns) {
      final band = _band(c.title);
      if (spans.isNotEmpty && spans.last.$1 == band) {
        spans.last = (band, spans.last.$2 + c.width + 6);
      } else {
        spans.add((band, c.width + 6));
      }
    }
    return Row(
      children: [
        const SizedBox(width: _lead),
        for (final (band, width) in spans)
          Container(
            width: width,
            height: 22,
            alignment: Alignment.center,
            color: band?.$2,
            child: band == null
                ? null
                : Text(
                    band.$1,
                    style: TextStyle(
                      color: band.$2.computeLuminance() > 0.4
                          ? Colors.black
                          : Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
      ],
    );
  }

  /// Działania na wierszu: w arkuszu w jednym menu, żeby zmieścić kolumny.
  Widget _actions(Circuit c) {
    if (sheet) {
      return SizedBox(
        width: 40,
        height: 36,
        child: Builder(
          builder: (context) => IconButton(
            tooltip: 'Więcej o punkcie',
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.more_vert, size: 18),
            onPressed: () => _showMenu(context, c, boxOf(context)!.center),
          ),
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (icon, tip, action) in [
          (Icons.open_in_full, 'Wszystkie pola', onEdit),
          (Icons.copy, 'Powiel bez wyników', onDuplicate),
          (Icons.delete_outline, 'Usuń punkt', onRemove),
        ])
          IconButton(
            icon: Icon(icon, size: 18),
            tooltip: tip,
            visualDensity: VisualDensity.compact,
            onPressed: () => action(c),
          ),
      ],
    );
  }

  /// Prawy przycisk w dowolnym miejscu wiersza.
  Widget _withMenu(BuildContext context, Circuit c, Widget row) => Listener(
    onPointerDown: (e) {
      if (e.buttons == kSecondaryButton) _showMenu(context, c, e.position);
    },
    child: row,
  );

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, size) => _table(context, size.maxWidth));

  Widget _table(BuildContext context, double available) {
    var columns = _columns();
    final theme = Theme.of(context);
    var width =
        columns.fold(0.0, (s, c) => s + c.width + 6) +
        _lead +
        (sheet ? 40 : 30 + 132);
    // ocena w arkuszu bierze całe wolne miejsce
    if (sheet && available > width + 16) {
      final last = columns.last;
      columns = [
        ...columns.take(columns.length - 1),
        (
          title: last.title,
          width: last.width + available - width - 16,
          cell: last.cell,
        ),
      ];
      width = available - 16;
    }
    final rows = <Object>[
      for (final g in groups) ...[g, ...g.circuits, ?addRow?.call(g)],
    ];
    Widget cell(double w, Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: SizedBox(width: w, child: child),
    );
    return _Sideways(
      child: SizedBox(
        width: width + 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (sheet)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: _bands(columns),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: _lead,
                    child: const Text('Lp.', textAlign: TextAlign.right),
                  ),
                  for (final c in columns)
                    cell(
                      c.width,
                      Text(c.title, style: theme.textTheme.labelMedium),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 88),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final row = rows[i];
                  if (row is Widget) return row;
                  if (row is CircuitGroup) {
                    final name = placeName(row.floor, row.room);
                    final title = Row(
                      children: [
                        Text(
                          name.isEmpty ? 'Obiekt' : name,
                          style: theme.textTheme.titleSmall,
                        ),
                        if (onRename != null)
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            tooltip: 'Zmień nazwę pomieszczenia',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => onRename!(row),
                          ),
                        if (onHere != null)
                          TextButton.icon(
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('punkt tutaj'),
                            onPressed: () => onHere!(row),
                          ),
                      ],
                    );
                    return sheet
                        ? Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.centerLeft,
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: title,
                          )
                        : Padding(
                            padding: const EdgeInsets.only(top: 12, bottom: 4),
                            child: title,
                          );
                  }
                  final c = row as Circuit;
                  final verdict = sheet ? null : test.verdict(p, c);
                  final line = Focus(
                    key: ValueKey(c.id),
                    canRequestFocus: false,
                    skipTraversal: true,
                    onFocusChange: (on) {
                      if (on) onSelect(c);
                    },
                    child: GestureDetector(
                      onTap: () => onSelect(c),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        decoration: BoxDecoration(
                          color: selected == c.id
                              ? theme.colorScheme.secondaryContainer
                              : sheet
                              ? theme.colorScheme.surfaceContainerLowest
                              : null,
                          border: sheet
                              ? Border(
                                  bottom: BorderSide(
                                    color: theme.colorScheme.outlineVariant,
                                  ),
                                )
                              : null,
                          borderRadius: sheet ? null : BorderRadius.circular(8),
                        ),
                        child: _withMenu(
                          context,
                          c,
                          Row(
                            children: [
                              SizedBox(
                                width: 32,
                                height: 36,
                                child: onMark == null
                                    ? null
                                    : Checkbox(
                                        value: marked?.contains(c.id) ?? false,
                                        onChanged: (_) => onMark!(c),
                                      ),
                              ),
                              SizedBox(
                                width: 28,
                                height: 36,
                                child: _position(context, c),
                              ),
                              for (final col in columns)
                                Listener(
                                  onPointerDown: (e) => _press(c, e),
                                  behavior: HitTestBehavior.opaque,
                                  child: cell(col.width, col.cell(c)),
                                ),
                              if (!sheet)
                                SizedBox(
                                  width: 30,
                                  child: verdict == null
                                      ? const Icon(Icons.remove, size: 20)
                                      : Tooltip(
                                          message: verdict.label,
                                          child: Icon(
                                            verdictIcon(verdict),
                                            color: verdictColor(verdict),
                                            size: 20,
                                          ),
                                        ),
                                ),
                              _actions(c),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                  return DragTarget<Circuit>(
                    key: ValueKey('cel-${c.id}'),
                    onWillAcceptWithDetails: (d) =>
                        onDropped != null && d.data.id != c.id,
                    onAcceptWithDetails: (d) => onDropped!(d.data, c),
                    builder: (context, over, _) => DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        border: over.isEmpty
                            ? null
                            : Border.all(
                                color: theme.colorScheme.primary,
                                width: 2,
                              ),
                      ),
                      child: line,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Przewijanie w bok z widocznym paskiem, także myszą.
class _Sideways extends StatefulWidget {
  const _Sideways({required this.child});
  final Widget child;
  @override
  State<_Sideways> createState() => _SidewaysState();
}

class _SidewaysState extends State<_Sideways> {
  final controller = ScrollController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: controller,
    thumbVisibility: true,
    notificationPredicate: (n) => n.metrics.axis == Axis.horizontal,
    child: SingleChildScrollView(
      controller: controller,
      scrollDirection: Axis.horizontal,
      child: widget.child,
    ),
  );
}
