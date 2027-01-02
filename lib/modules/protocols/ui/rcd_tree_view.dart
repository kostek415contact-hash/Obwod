import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/protocols/data/linking.dart';
import 'package:obwod/modules/protocols/ui/inline_cell.dart';
import 'package:obwod/modules/protocols/ui/link_isolation.dart';
import 'package:obwod/modules/protocols/data/bulk.dart';
import 'package:obwod/modules/protocols/ui/bulk_protection.dart';
import 'package:obwod/modules/protocols/data/breakers.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';
import 'package:obwod/modules/protocols/data/copy.dart';
import 'package:obwod/modules/protocols/data/tree.dart';
import 'package:obwod/modules/protocols/ui/device_panel.dart';
import 'package:obwod/modules/protocols/ui/merge_points.dart';
import 'package:obwod/modules/protocols/ui/point_entry.dart';
import 'package:obwod/modules/protocols/ui/labels.dart';

/// Od tej szerokości panel stoi obok drzewa; węziej wysuwa się od dołu.
part 'rcd_tree_cells.dart';
part 'rcd_tree_tools.dart';

const _sideFrom = 980.0;

/// Pozycja menu, której nie da się pomylić z nazwą rozdzielnicy.
const _newBoard = '\u001f';

/// Pomiary jako drzewo: różnicówki, za nimi obwody, osobno obwody bez RCD.
class RcdTreeView extends StatefulWidget {
  const RcdTreeView(
    this.p, {
    super.key,
    required this.change,
    required this.typed,
    required this.onDuplicate,
    required this.onRemove,
    required this.header,
    this.onUndo,
    this.protocols = const [],
    this.jump,
  });

  final Protocol p;
  final List<Protocol> protocols;
  final ValueNotifier<String?>? jump;
  final void Function(VoidCallback) change, typed;
  final void Function(Circuit) onDuplicate, onRemove;

  /// Pasek nad drzewem; dostaje przyciski dodawania.
  final List<Widget> Function(List<Widget> add) header;

  /// Cofnięcie ostatniej zmiany; null, gdy nie ma czego.
  final VoidCallback? onUndo;

  @override
  State<RcdTreeView> createState() => _RcdTreeViewState();
}

class _RcdTreeViewState extends State<RcdTreeView> {
  Protocol get p => widget.p;

  /// Wybrana rozdzielnica; nowa istnieje, póki nic w niej nie ma.
  String? board;

  /// Pozycja pokazana w panelu.
  String? selected;

  /// Obwody bez różnicówki zaznaczone do przypisania.
  final marked = <String>{};

  /// Widać tylko obwody, w których czegoś brakuje.
  bool onlyGaps = false;

  /// Pola odczytów na liście: ich kolejność w kolumnach dla Entera.
  final nodes = <(String, int), FocusNode>{};
  final order = <List<String>>[[], [], []];
  String? editing;

  /// Rośnie po wpisaniu na liście; panel z boku czyta wtedy od nowa.
  int revision = 0;

  /// [setState] dla części w osobnym pliku.
  void update(VoidCallback f) => setState(f);

  /// W panelu cały obwód, a nie jeden punkt.
  bool whole = false;

  /// Zwinięte obwody i ten, pod którym otwarty jest wiersz nowego punktu.
  final folded = <String>{};
  String? adding;

  /// Okno od dołu, które trzeba odświeżać razem z drzewem.
  StateSetter? sheet;

  @override
  void initState() {
    super.initState();
    widget.jump?.addListener(_jumped);
    // zakładka mogła dopiero powstać, już z prośbą o przejście
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumped());
  }

  void _jumped() {
    final c = byId(widget.jump?.value);
    if (!mounted || c == null) return;
    widget.jump!.value = null;
    setState(() {
      board = c.board;
      unfold(c);
    });
    open(c.id, breaker: isoOnly(c));
    _reveal(c.id);
  }

  @override
  void didUpdateWidget(RcdTreeView old) {
    super.didUpdateWidget(old);
    final refresh = sheet;
    if (refresh != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && sheet == refresh) refresh(() {});
      });
    }
  }

  Circuit? byId(String? id) => p.circuits.where((c) => c.id == id).firstOrNull;

  String get current {
    final boards = boardsOf(p.circuits);
    final chosen = board;
    return chosen != null ? chosen : boards.first;
  }

  /// Nowy obwód pod [device] albo bez różnicówki.
  /// Nowa pozycja ląduje często poza ekranem: lista sama do niej przewija.
  final _scroll = ScrollController();
  final _newRow = GlobalKey();
  String? _shown;

  Widget _anchor(String id, Widget child) =>
      id == _shown ? KeyedSubtree(key: _newRow, child: child) : child;

  void _reveal(String id) {
    setState(() => _shown = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _newRow.currentContext?.findRenderObject();
      if (!mounted || row == null || !_scroll.hasClients) return;
      // tylko ta lista: Scrollable.ensureVisible przewinąłby też kroki
      _scroll.position.ensureVisible(
        row,
        alignment: .3,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    widget.jump?.removeListener(_jumped);
    _scroll.dispose();
    for (final node in nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void addCircuit(Circuit? device) {
    final here = [
      for (final c in p.circuits)
        if (c.board == current) c,
    ];
    final last = here.where((c) => !rcdOnly(c)).lastOrNull ?? here.lastOrNull;
    final c = nextPoint(here, level: last?.level ?? '', room: last?.room ?? '');
    c
      // każdy obwód w drzewie to własny wyłącznik
      ..isoShared = false
      ..symbol = nextSymbol(p.circuits)
      ..board = current
      ..noLoop = false;
    unlinkRcd(c);
    if (device != null) linkRcd(c, device);
    widget.change(() => p.circuits.add(c));
    unfold(c);
    open(c.id);
    _reveal(c.id);
  }

  void addDevice() {
    final chosen = byId(selected);
    final above = chosen != null && rcdOnly(chosen) && chosen.selective
        ? chosen
        : null;
    final c = Circuit(
      board: current,
      network: p.circuits.lastOrNull?.network ?? '',
      rcdMa: 30,
      rcdType: 'A',
      rcdFrom: above?.id ?? '',
      noLoop: true,
      isoShared: true,
    );
    widget.change(() => p.circuits.add(c));
    unfold(c);
    open(c.id);
    _reveal(c.id);
  }

  Future<void> addBoard() async {
    final v = await askFields(context, 'Nowa rozdzielnica', {
      'Nazwa (np. RP1)': 'RP${boardsOf(p.circuits).length}',
    }, validate: (v) => v[0].trim().isEmpty ? 'Podaj nazwę.' : null);
    if (v == null || !mounted) return;
    setState(() {
      board = v[0].trim() == 'RG' ? '' : v[0].trim();
      selected = null;
      marked.clear();
    });
  }

  /// Zaznacza pozycję; na wąskim ekranie otwiera jej panel od dołu.
  void open(String id, {bool breaker = false}) {
    setState(() {
      selected = id;
      whole = breaker;
    });
    if (MediaQuery.sizeOf(context).width >= _sideFrom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || sheet != null) return;
      await showSheet<void>(
        context,
        (dialog) => StatefulBuilder(
          builder: (context, refresh) {
            sheet = refresh;
            final c = byId(selected);
            if (c == null) return const SizedBox.shrink();
            return panel(c, close: () => Navigator.pop(dialog));
          },
        ),
      );
      sheet = null;
    });
  }

  Widget panel(Circuit c, {VoidCallback? close, VoidCallback? hide}) {
    void leave(void Function(Circuit) run) {
      close?.call();
      run(c);
    }

    final points = pointsOf(p.circuits, c);
    final kind = points.length < 2 && !isoOnly(c)
        ? PanelKind.single
        : whole
        ? PanelKind.breaker
        : PanelKind.point;
    return DevicePanel(
      p,
      c,
      key: ValueKey((c.id, kind, revision)),
      kind: kind,
      protocols: widget.protocols,
      onAddPoint: rcdOnly(c) || kind == PanelKind.point
          ? null
          : () {
              close?.call();
              setState(() {
                adding = c.id;
                folded.remove(breakerKey(p.circuits, c));
              });
            },
      change: widget.change,
      typed: widget.typed,
      onDuplicate: () => leave(widget.onDuplicate),
      onRemove: () => leave(widget.onRemove),
      onClose: close,
      onHide: hide,
      onCopyAll: () {
        close?.call();
        copyAll(c);
      },
    );
  }

  /// Obwód albo różnicówka z obwodami jeszcze raz, bez odczytów.
  void copyAll(Circuit c) {
    final made = rcdOnly(c)
        ? copyDevice(p.circuits, c)
        : copyBreaker(p.circuits, c);
    if (made.isEmpty) return;
    undoable(
      rcdOnly(c) ? 'Powielono różnicówkę.' : 'Powielono obwód.',
      () => p.circuits.addAll(made),
    );
    unfold(made.first);
    setState(() {
      selected = made.first.id;
      whole = made.length > 1;
    });
    _reveal(made.first.id);
  }

  /// Stan sprzed zmiany, do przycisku „Cofnij”.
  (List<Map<String, dynamic>>, Map<String, String>) snapshot() =>
      ([for (final c in p.circuits) c.toJson()], {...p.forms});

  void offerUndo(
    String done,
    (List<Map<String, dynamic>>, Map<String, String>) before,
  ) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(done),
        persist: false,
        action: SnackBarAction(
          label: 'Cofnij',
          onPressed: () => widget.change(() {
            p.circuits
              ..clear()
              ..addAll(before.$1.map(Circuit.fromJson));
            p.forms
              ..clear()
              ..addAll(before.$2);
          }),
        ),
      ),
    );

  /// Łączenia i przenosiny da się cofnąć.
  void undoable(String done, VoidCallback run) {
    final before = snapshot();
    widget.change(run);
    offerUndo(done, before);
  }

  void assign(Circuit device) {
    undoable('Przypisano do różnicówki.', () {
      for (final c in p.circuits.toList()) {
        if (marked.contains(c.id)) place(c, device);
      }
    });
    setState(marked.clear);
  }

  /// Przestawia cały obwód, w którym jest [c].
  void place(Circuit c, Circuit? device) {
    final points = pointsOf(p.circuits, c);
    final rcbo = rcboOf(points);
    if (rcdOnly(c) || points.length < 2) {
      placeUnder(p.circuits, c, device);
    } else if (rcbo != null) {
      // punkty za RCBO idą razem z nim
      placeUnder(p.circuits, rcbo, device);
      for (final o in points) {
        o.board = rcbo.board;
      }
    } else {
      for (final o in points) {
        placeUnder(p.circuits, o, device);
      }
    }
    // przeniesione nie może zniknąć pod zwiniętą różnicówką
    unfold(c);
  }

  /// Łączy dwa wpisy tej samej różnicówki; zostaje ten wcześniejszy.
  Future<void> merge(Circuit a, Circuit b) async {
    final both = [a, b]
      ..sort((x, y) => p.circuits.indexOf(x) - p.circuits.indexOf(y));
    final above = [
      for (final c in both)
        if (c.rcdFrom != a.id && c.rcdFrom != b.id) c.rcdFrom,
    ].where((id) => id.isNotEmpty).firstOrNull;
    final before = snapshot();
    final done = await mergePoints(context, p, widget.change, both);
    if (!done || !mounted) return;
    // dialog pozwala wskazać, który wpis zostaje
    final kept = p.circuits.where((c) => c == a || c == b).firstOrNull;
    if (kept == null) return;
    widget.change(() {
      kept.rcdFrom = above ?? '';
      for (final o in p.circuits) {
        if (o.rcdShared && o.rcdFrom == kept.id) linkRcd(o, kept);
      }
    });
    setState(() => selected = kept.id);
    offerUndo('Połączono różnicówki.', before);
  }

  /// Różnicówkę upuszczoną na drugą można połączyć albo ustawić za nią.
  Future<void> dropped(Circuit moved, Circuit on) async {
    final numbers = rcdNumbers(p.circuits);
    final same = await showDialog<bool>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('RCD${numbers[moved.id]} na RCD${numbers[on.id]}'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('To ta sama różnicówka: połącz'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, false),
            child: Text('Zasilana z RCD${numbers[on.id]}: ustaw za nią'),
          ),
        ],
      ),
    );
    if (same == null || !mounted) return;
    if (same) {
      await merge(on, moved);
    } else {
      undoable('Przeniesiono.', () => place(moved, on));
    }
  }

  void join() {
    final chosen = [
      for (final c in p.circuits)
        if (marked.contains(c.id)) c,
    ];
    // obwodem zostaje pomiar izolacji, jeśli jest wśród zaznaczonych
    final target = chosen.where(isoOnly).firstOrNull ?? chosen.first;
    undoable(
      'Połączono w jeden obwód.',
      () => joinBreaker(p.circuits, [
        for (final c in chosen)
          if (c != target) c,
      ], target),
    );
    setState(marked.clear);
  }

  static String _iso(Circuit c) {
    if (c.isoShared) return '';
    final v = c.iso['L-PE'] ?? c.iso['L1-PE'] ?? c.iso['L-PEN'];
    return v ?? (c.riso != null ? formatNumber(c.riso) : '');
  }

  Widget mark(Circuit c) {
    final (icon, color) = switch (p.assessCircuit(c).verdict) {
      Verdict.ok => (Icons.check_circle, Colors.green),
      Verdict.fail => (Icons.cancel, Theme.of(context).colorScheme.error),
      Verdict.incomplete => (Icons.circle_outlined, Colors.grey),
    };
    return Tooltip(
      message: p.assessCircuit(c).verdict.label,
      child: Icon(icon, size: 16, color: color),
    );
  }

  /// Pozycja, którą można przeciągnąć na różnicówkę.
  Widget movable(Circuit c, Widget child) {
    final label = Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Text(c.name.isEmpty ? breakerLabel(c) : c.name),
      ),
    );
    // na telefonie zwykłe przeciągnięcie przewija listę
    return MediaQuery.sizeOf(context).width < 600
        ? LongPressDraggable<Circuit>(data: c, feedback: label, child: child)
        : Draggable<Circuit>(data: c, feedback: label, child: child);
  }

  Widget target(Circuit? device, Widget child) => DragTarget<Circuit>(
    onWillAcceptWithDetails: (d) => d.data.id != device?.id,
    onAcceptWithDetails: (d) => device != null && rcdOnly(d.data)
        ? dropped(d.data, device)
        : undoable('Przeniesiono.', () => place(d.data, device)),
    builder: (_, over, _) =>
        Opacity(opacity: over.isEmpty ? 1 : .6, child: child),
  );

  Widget bar(Circuit c, int number) {
    final colors = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final on = selected == c.id;
    // oba czasy osobno: po połączeniu różnicówek są często oba
    final readings = [
      if (c.rcdTime != null) 'czas ${formatNumber(c.rcdTime, 0)} ms',
      if (c.rcdTime5 != null) '5×IΔn ${formatNumber(c.rcdTime5, 0)} ms',
      if (c.rcdTrip != null) 'IΔ ${formatNumber(c.rcdTrip, 1)} mA',
    ].join(wide ? ' · ' : '\n');
    final about = [
      '${c.rcdMa} mA',
      if (c.rcdType.isNotEmpty) 'typ ${c.rcdType}',
      if (c.selective) 'selektywna S',
      if (c.name.isNotEmpty && !autoRcdName(c.name)) c.name,
    ].join(' · ');
    return target(
      c,
      movable(
        c,
        Material(
          color: on ? colors.primary : colors.primaryContainer,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => open(c.id),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: on ? colors.onPrimary : colors.onPrimaryContainer,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
                child: Row(
                  children: [
                    Text(
                      'RCD$number',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(about, overflow: TextOverflow.ellipsis),
                    ),
                    Text(readings.isEmpty ? 'brak pomiaru' : readings),
                    const SizedBox(width: 10),
                    mark(c),
                    IconButton(
                      tooltip: folded.contains(_rcdKey(c))
                          ? 'Rozwiń różnicówkę'
                          : 'Zwiń różnicówkę',
                      visualDensity: VisualDensity.compact,
                      color: on ? colors.onPrimary : colors.onPrimaryContainer,
                      icon: Icon(
                        folded.contains(_rcdKey(c))
                            ? Icons.expand_more
                            : Icons.expand_less,
                        size: 18,
                      ),
                      onPressed: () => setState(
                        () => folded.contains(_rcdKey(c))
                            ? folded.remove(_rcdKey(c))
                            : folded.add(_rcdKey(c)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget cells(Widget zab, Widget name, List<Widget> values, bool wide) => Row(
    children: [
      SizedBox(width: 52, child: zab),
      Expanded(child: name),
      if (wide)
        for (final v in values) SizedBox(width: 132, child: v),
    ],
  );

  Widget line(
    Circuit c, {
    bool loose = false,
    bool inside = false,
    bool own = true,
  }) {
    final colors = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    // wspólną izolację ocenia nagłówek obwodu, nie punkt, w którym jest zapisana
    final seen = own ? c : (Circuit.fromJson(c.toJson())..isoShared = true);
    final sub = [
      if (c.testsRcd)
        '${c.rcbo ? 'RCBO' : 'RCD'} ${c.rcdMa} mA ${c.rcdType}'
      else if (c.hasRcd && loose && rcdSource(p.circuits, c) == null)
        '${c.rcdMa} mA: nie wiadomo, za którą',
      if (c.room.isNotEmpty) c.room,
      ...explain(p, seen),
      ...lacking(p, seen),
      if (!wide) ...[
        if (c.zs != null) 'Zs ${formatNumber(c.zs)} Ω',
        if (own && _iso(c).isNotEmpty) 'Izolacja ${_iso(c)} MΩ',
        if (c.pe != null) 'PE ${formatNumber(c.pe)}',
      ],
    ].join(' · ');
    final row = movable(
      c,
      Material(
        color: selected == c.id && !(inside && whole)
            ? colors.secondaryContainer
            : colors.surfaceContainerLow,
        child: InkWell(
          onTap: () => open(c.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
            child: Row(
              children: [
                if (inside)
                  const SizedBox(width: 24)
                else if (loose)
                  Checkbox(
                    value: marked.contains(c.id),
                    visualDensity: VisualDensity.compact,
                    onChanged: (on) => setState(
                      () => on! ? marked.add(c.id) : marked.remove(c.id),
                    ),
                  ),
                Expanded(
                  child: cells(
                    Text(
                      inside ? '' : breakerLabel(c),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name.isEmpty ? 'bez nazwy' : c.name),
                        if (sub.isNotEmpty) Text(sub, style: small),
                      ],
                    ),
                    !wide
                        ? const []
                        : [
                            if (isoOnly(c)) const SizedBox() else zsCell(c),
                            // w obwodzie z punktami izolacja jest w nagłówku
                            if (own && (!inside || _iso(c).isNotEmpty))
                              isoCell(c)
                            else
                              const SizedBox(),
                            if (isoOnly(c)) const SizedBox() else peCell(c),
                          ],
                    wide,
                  ),
                ),
                mark(seen),
                if (inside && !isoOnly(c))
                  IconButton(
                    tooltip: 'Wyjmij z obwodu',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.call_split, size: 18),
                    onPressed: () => undoable(
                      'Wyjęto z obwodu.',
                      () => leaveBreaker(p.circuits, c),
                    ),
                  ),
                if (!inside && !rcdOnly(c))
                  IconButton(
                    tooltip: 'Punkt w tym obwodzie',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add, size: 18),
                    onPressed: () => setState(() => adding = c.id),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return _anchor(c.id, row);
  }

  /// Punkt upuszczony na obwód dołącza do niego.
  Widget joinTarget(List<Circuit> points, Widget child) => DragTarget<Circuit>(
    onWillAcceptWithDetails: (d) =>
        !rcdOnly(d.data) && !points.contains(d.data),
    onAcceptWithDetails: (d) => undoable(
      'Dodano do obwodu.',
      () => joinBreaker(p.circuits, pointsOf(p.circuits, d.data), points.first),
    ),
    builder: (_, over, _) =>
        Opacity(opacity: over.isEmpty ? 1 : .6, child: child),
  );

  /// Nagłówek obwodu z wieloma punktami: zabezpieczenie i izolacja raz.
  Widget head(List<Circuit> points, {bool loose = false}) {
    final colors = Theme.of(context).colorScheme;
    final small = Theme.of(context).textTheme.bodySmall;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final key = breakerKey(p.circuits, points.first);
    final holder = isolationOf(points);
    final rcbo = rcboOf(points);
    final main = rcbo ?? holder;
    final verdicts = {for (final c in points) p.assessCircuit(c).verdict};
    final (icon, color) = verdicts.contains(Verdict.fail)
        ? (Icons.cancel, colors.error)
        : verdicts.contains(Verdict.incomplete)
        ? (Icons.circle_outlined, Colors.grey)
        : (Icons.check_circle, Colors.green);
    final iso = holder.isoShared ? '' : _iso(holder);
    final count = points.where((c) => !isoOnly(c)).length;
    final sub = [
      count == 0 ? 'przeciągnij tu punkty' : 'punktów: $count',
      if (rcbo != null) 'RCBO ${rcbo.rcdMa} mA ${rcbo.rcdType}',
      // puste kółko ma mieć powód
      ...{
        for (final c in points) ...[...explain(p, c), ...lacking(p, c)],
      },
      if (!wide) iso.isEmpty ? 'brak izolacji' : 'Izolacja $iso MΩ',
    ].join(' · ');
    final all = points.every((c) => marked.contains(c.id));
    return DragTarget<Circuit>(
      onWillAcceptWithDetails: (d) =>
          !rcdOnly(d.data) && !points.contains(d.data),
      onAcceptWithDetails: (d) => undoable(
        'Dodano do obwodu.',
        () =>
            joinBreaker(p.circuits, pointsOf(p.circuits, d.data), points.first),
      ),
      builder: (_, over, _) => movable(
        main,
        Material(
          color: selected == main.id && whole || over.isNotEmpty
              ? colors.secondaryContainer
              : colors.surfaceContainerHigh,
          child: InkWell(
            onTap: () => open(main.id, breaker: true),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
              child: Row(
                children: [
                  if (loose)
                    Checkbox(
                      value: all,
                      visualDensity: VisualDensity.compact,
                      onChanged: (on) => setState(() {
                        for (final c in points) {
                          on! ? marked.add(c.id) : marked.remove(c.id);
                        }
                      }),
                    ),
                  Expanded(
                    child: cells(
                      Text(
                        breakerLabel(points.first),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Obwód ${breakerTitle(points)}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(sub, style: small),
                        ],
                      ),
                      [
                        const SizedBox(),
                        if (wide) isoCell(holder) else const SizedBox(),
                        const SizedBox(),
                      ],
                      wide,
                    ),
                  ),
                  Icon(icon, size: 16, color: color),
                  IconButton(
                    tooltip: folded.contains(key) ? 'Rozwiń' : 'Zwiń',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      folded.contains(key)
                          ? Icons.expand_more
                          : Icons.expand_less,
                      size: 18,
                    ),
                    onPressed: () => setState(
                      () => folded.contains(key)
                          ? folded.remove(key)
                          : folded.add(key),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Obwód: jeden wiersz, gdy ma jeden punkt, inaczej nagłówek z punktami.
  List<Widget> breaker(List<Circuit> points, {bool loose = false}) {
    final key = breakerKey(p.circuits, points.first);
    final entry = points.any((c) => c.id == adding)
        ? PointEntry(
            key: ValueKey(('nowy', adding)),
            hint: followingName(p.circuits, points.last.name),
            add: (name, zs, pe) => widget.change(
              () => addPoint(
                p.circuits,
                points.first,
                name: name,
                zs: zs,
                pe: pe,
              ),
            ),
            close: () => setState(() => adding = null),
          )
        : null;
    final holder = isolationOf(points);
    if (points.length < 2 && !isoOnly(points.single)) {
      return [joinTarget(points, line(points.single, loose: loose)), ?entry];
    }
    // sam pomiar izolacji nie ma własnego wiersza, tylko nagłówek
    final title = head(points, loose: loose);
    return [
      isoOnly(holder) ? _anchor(holder.id, title) : title,
      if (!folded.contains(key)) ...[
        // izolacja obwodu jest w nagłówku; każda dodatkowa ma swój wiersz
        for (final c in points)
          if (!(c == holder && isoOnly(c)))
            line(c, inside: true, own: c != holder),
        entry ??
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 60),
                child: TextButton.icon(
                  onPressed: () => setState(() => adding = points.first.id),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('punkt'),
                ),
              ),
            ),
      ],
    ];
  }

  Widget addHere(Circuit? device) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: () => addCircuit(device),
      icon: const Icon(Icons.add, size: 18),
      label: const Text('obwód tutaj'),
    ),
  );

  List<Widget> rows(RcdTree tree) {
    final numbers = rcdNumbers(p.circuits);
    final out = <Widget>[];
    for (final column in order) {
      column.clear();
    }
    final wide = MediaQuery.sizeOf(context).width >= 600;
    Widget indented(int depth, Widget child) => Padding(
      padding: EdgeInsets.only(left: depth * (wide ? 28.0 : 14.0)),
      child: child,
    );
    // przycisk „obwód tutaj” po ostatnim obwodzie różnicówki
    final open = <RcdRow>[];
    void finish(int depth) {
      while (open.isNotEmpty && open.last.depth >= depth) {
        final d = open.removeLast();
        if (!onlyGaps) out.add(indented(d.depth, addHere(d.c)));
      }
    }

    final done = <String>{};
    // głębokość zwiniętej różnicówki, pod którą wiersze są schowane
    int? hidden;
    for (final r in tree.protected) {
      if (hidden != null && r.depth > hidden) continue;
      hidden = null;
      if (r.device) {
        if (!_deviceShows(tree, r)) continue;
        finish(r.depth);
        out.add(
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: indented(
              r.depth,
              _anchor(r.c.id, bar(r.c, numbers[r.c.id]!)),
            ),
          ),
        );
        if (folded.contains(_rcdKey(r.c))) {
          hidden = r.depth;
          out.add(indented(r.depth, _foldedNote(tree, r)));
        } else {
          open.add(r);
        }
      } else if (done.add(breakerKey(p.circuits, r.c))) {
        final points = pointsOf(p.circuits, r.c);
        if (!_shows(points)) continue;
        for (final w in breaker(points, loose: true)) {
          out.add(indented(r.depth, w));
        }
      }
    }
    finish(0);
    {
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: target(
            null,
            Material(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: Row(
                  children: [
                    Text(
                      'Bez różnicówki',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    for (final c in tree.open) {
      if (done.add(breakerKey(p.circuits, c)) &&
          _shows(pointsOf(p.circuits, c))) {
        out.addAll(breaker(pointsOf(p.circuits, c), loose: true));
      }
    }
    out.add(addHere(null));
    return out;
  }

  static String _rcdKey(Circuit c) => 'rcd:${c.id}';

  /// Rozwija obwód i wszystkie różnicówki nad nim.
  void unfold(Circuit c) {
    folded.remove(breakerKey(p.circuits, c));
    final seen = <String>{};
    for (
      var above = rcdSource(p.circuits, c);
      above != null && seen.add(above.id);
      above = rcdSource(p.circuits, above)
    ) {
      folded.remove(_rcdKey(above));
    }
  }

  /// Co siedzi pod zwiniętą różnicówką.
  Widget _foldedNote(RcdTree tree, RcdRow r) {
    final circuits = <String>{};
    var missing = 0;
    for (final o in tree.protected.skip(tree.protected.indexOf(r) + 1)) {
      if (o.depth <= r.depth) break;
      if (o.device) {
        if (_lacks(o.c)) missing++;
      } else if (circuits.add(breakerKey(p.circuits, o.c))) {
        missing += _gapsIn(pointsOf(p.circuits, o.c)).length;
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Text(
        'zwinięte · obwodów: ${circuits.length}'
        '${missing > 0 ? ' · braków: $missing' : ''}',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }

  /// Różnicówka zostaje, gdy sama ma brak albo coś pod nią.
  bool _deviceShows(RcdTree tree, RcdRow r) {
    if (!onlyGaps || r.c.id == selected || _lacks(r.c)) return true;
    for (final o in tree.protected.skip(tree.protected.indexOf(r) + 1)) {
      if (o.depth <= r.depth) break;
      if (o.device ? _lacks(o.c) : _shows(pointsOf(p.circuits, o.c))) {
        return true;
      }
    }
    return false;
  }

  /// Osobno obwody, punkty i różnicówki: na liście to różne rzeczy.
  String _counts() {
    final usual = [
      for (final c in p.circuits)
        if (!rcdOnly(c)) c,
    ];
    final circuits = {for (final c in usual) breakerKey(p.circuits, c)};
    return 'Obwody: ${circuits.length}. '
        'Punkty: ${usual.where((c) => !isoOnly(c)).length}. '
        'Różnicówki: ${p.circuits.where(rcdOnly).length}.';
  }

  Widget addOneButton(Circuit? chosen) => FilledButton.icon(
    onPressed: () => addCircuit(
      chosen != null && rcdOnly(chosen) && chosen.board == current
          ? chosen
          : null,
    ),
    icon: const Icon(Icons.add),
    label: const Text('Obwód'),
  );

  @override
  Widget build(BuildContext context) {
    final boards = {...boardsOf(p.circuits), current}.toList();
    final tree = rcdTree(p.circuits, current);
    marked.removeWhere(
      (id) => !p.circuits.any((c) => c.id == id && c.board == current),
    );
    final chosen = byId(selected);
    final side = MediaQuery.sizeOf(context).width >= _sideFrom;
    final screen = MediaQuery.sizeOf(context);
    final wide = screen.width >= 600;
    // na niskim ekranie przypięta góra zasłoniłaby listę
    final pinned = wide && screen.height >= 600;
    final missing = missingShared(p.circuits);
    final add = [
      if (pinned) addOneButton(chosen),
      FilledButton.tonalIcon(
        onPressed: addDevice,
        icon: const Icon(Icons.add),
        label: const Text('Różnicówka'),
      ),
      PopupMenuButton<String>(
        tooltip: 'Rozdzielnica',
        onSelected: (b) => b == _newBoard
            ? addBoard()
            : setState(() {
                board = b;
                selected = null;
                marked.clear();
              }),
        itemBuilder: (_) => [
          for (final b in boards)
            PopupMenuItem(value: b, child: Text(boardName(b))),
          const PopupMenuItem(
            value: _newBoard,
            child: Text('+ Nowa rozdzielnica'),
          ),
        ],
        child: Chip(label: Text('${boardName(current)} ▾')),
      ),
    ];
    final top = [
      ...widget.header(add),
      gapBar(
        tree,
        Text(
          '${_counts()} Ocena: ${p.verdict.label}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      if (missing.isNotEmpty)
        Text(
          missing.join('. '),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (wide)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 40, 4),
          child: DefaultTextStyle.merge(
            style: Theme.of(context).textTheme.labelSmall,
            child: cells(const Text('Zab.'), const Text('Obwód'), const [
              Text('Pętla [Ω]'),
              Text('Izolacja [MΩ]'),
              Text('Ciągłość [Ω]'),
            ], true),
          ),
        ),
    ];
    // wszystkie wiersze naraz: do nowego da się przewinąć, gdy jest daleko
    final list = SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 80),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [if (!pinned) ...top, ...rows(tree)],
      ),
    );
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: pinned
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: top,
                            ),
                          ),
                          Expanded(child: list),
                        ],
                      )
                    : list,
              ),
              if (side && chosen != null && chosen.board == current) ...[
                const VerticalDivider(width: 1),
                SizedBox(
                  width: 360,
                  child: panel(
                    chosen,
                    hide: () => setState(() => selected = null),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (marked.isNotEmpty)
          assignBar(tree)
        // na telefonie dodawanie i cofanie są zawsze pod kciukiem
        else if (!pinned)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: Row(
              children: [
                Expanded(child: addOneButton(chosen)),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: 'Cofnij',
                  onPressed: widget.onUndo,
                  icon: const Icon(Icons.undo),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
