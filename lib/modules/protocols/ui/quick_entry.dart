import 'package:flutter/material.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/ui/keypad.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/circuit_table.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';
import 'package:obwod/modules/protocols/ui/instructions_screen.dart';

/// Kolejne punkty bez wyniku: wpisz odczyt, Enter i następny.
class QuickEntry extends StatefulWidget {
  const QuickEntry(
    this.app,
    this.p,
    this.test,
    this.points, {
    required this.save,
    super.key,
  });
  final AppData app;
  final Protocol p;
  final Test test;

  /// Punkty do uzupełnienia, według [Circuit.id].
  final List<String> points;
  final void Function(Circuit) save;

  /// Czego brakuje dla tego badania, w kolejności drzewa.
  static List<String> waiting(Protocol p, Test test) => [
    for (final c in p.ordered)
      if (switch (test) {
        Test.loop => c.zs == null,
        Test.rcd => c.testsRcd && c.rcdTime == null,
        Test.insulation => !c.isoShared && c.iso.isEmpty && c.riso == null,
        Test.continuity => c.pe == null,
      })
        c.id,
  ];

  @override
  State<QuickEntry> createState() => _QuickEntryState();
}

class _QuickEntryState extends State<QuickEntry> {
  late Test test = widget.test;
  late List<String> points = widget.points;
  int at = 0;
  final value = TextEditingController();
  final second = TextEditingController();
  final focus = FocusNode();
  final secondFocus = FocusNode();

  /// Wcześniejsze badania tego klienta, do podglądu obok nowego odczytu.
  late final older = earlier(widget.p, widget.app.protocols.all());

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    value.dispose();
    second.dispose();
    focus.dispose();
    secondFocus.dispose();
    super.dispose();
  }

  Circuit get current =>
      widget.p.circuits.firstWhere((c) => c.id == points[at]);

  /// Po cofnięciu widać to, co już wpisano.
  void load() {
    value.clear();
    second.clear();
    if (at >= points.length) return;
    final c = current;
    switch (test) {
      case Test.loop:
        value.text = formatNumber(c.zs, 3);
      case Test.rcd:
        value.text = formatNumber(c.rcdTime, 3);
        second.text = formatNumber(c.rcdTrip, 3);
      case Test.insulation:
        final all = c.iso.values.toSet();
        if (all.length == 1) value.text = all.single;
      case Test.continuity:
        value.text = formatNumber(c.pe, 3);
    }
  }

  /// Punkt z wpisanymi wartościami; null, gdy nie ma czego zapisać.
  Circuit? typedPoint() {
    final c = Circuit.fromJson(current.toJson());
    final text = value.text.trim();
    switch (test) {
      case Test.loop:
        c.zs = parseNumber(text);
        if (c.zs == null) return null;
      case Test.rcd:
        c.rcdTime = parseNumber(text);
        c.rcdTrip = parseNumber(second.text) ?? c.rcdTrip;
        if (c.rcdTime == null) return null;
      case Test.insulation:
        if (parseInsulation(text) == null) return null;
        for (final pair in isolationPairs(
          c.phases,
          widget.p.networkOf(c),
          pen: c.pen,
        )) {
          c.iso[pair] = text;
        }
      case Test.continuity:
        c.pe = parseNumber(text);
        if (c.pe == null) return null;
    }
    return c;
  }

  void go(int to) {
    setState(() {
      at = to;
      load();
    });
    focus.requestFocus();
  }

  void enter() {
    final c = typedPoint();
    if (c == null) return;
    widget.save(c);
    go(at + 1);
  }

  void switchTo(Test t) {
    test = t;
    points = QuickEntry.waiting(widget.p, t);
    go(0);
  }

  void key(String k) {
    final target = secondFocus.hasFocus ? second : value;
    setState(() => target.text = typed(target.text, k));
  }

  /// Niski ekran: klawiatura i wynik muszą się zmieścić razem.
  bool get short => MediaQuery.sizeOf(context).height < 700;

  Widget field(
    TextEditingController controller,
    String label, {
    bool first = false,
  }) => TextField(
    controller: controller,
    focusNode: first ? focus : secondFocus,
    autofocus: first,
    // znak „>” przy izolacji wymaga innej klawiatury
    keyboardType: usesKeypad
        ? TextInputType.none
        : test == Test.insulation
        ? TextInputType.visiblePassword
        : const TextInputType.numberWithOptions(decimal: true),
    showCursor: true,
    inputFormatters: test == Test.insulation ? insulationInput : decimalInput,
    textInputAction: TextInputAction.done,
    style: TextStyle(fontSize: short ? 28 : 44, fontWeight: FontWeight.bold),
    decoration: InputDecoration(
      isDense: short,
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    onChanged: (_) => setState(() {}),
    // kursor zostaje w polu na kolejny punkt
    onEditingComplete: enter,
  );

  /// Pasek pokazujący, jak blisko granicy jest odczyt.
  Widget gauge(double now, double limit) {
    final over = now > limit;
    final color = verdictColor(over ? Verdict.fail : Verdict.ok);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinearProgressIndicator(
          value: (now / limit).clamp(0.0, 1.0),
          minHeight: 10,
          color: color,
          borderRadius: BorderRadius.circular(5),
        ),
        const SizedBox(height: 4),
        Text(
          over
              ? 'za duża · dopuszczalnie ${formatNumber(limit, 3)} Ω'
              : 'mieści się · dopuszczalnie ${formatNumber(limit, 3)} Ω',
          style: TextStyle(color: color, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget warning(String text) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border.all(color: Colors.amber.shade700, width: 2),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(Icons.warning_amber, color: Colors.amber.shade700),
        const SizedBox(width: 10),
        Expanded(child: Text('Wynik nietypowy. $text')),
        Column(
          children: [
            TextButton(
              onPressed: () {
                setState(value.clear);
                focus.requestFocus();
              },
              child: const Text('Popraw'),
            ),
            TextButton(
              onPressed: () {
                if (typedPoint() case final c?) {
                  keepReading(widget.p, c, switch (test) {
                    Test.rcd => Reading.rcd,
                    Test.insulation => Reading.insulation,
                    _ => Reading.loop,
                  });
                  enter();
                }
              },
              child: const Text('Zostaw'),
            ),
          ],
        ),
      ],
    ),
  );

  /// Na komputerze obok wpisywania jest lista punktów.
  Widget entry(BuildContext context, Widget Function() list, Widget pad) {
    if (!isWide(context)) return pad;
    return Row(
      children: [
        SizedBox(width: 360, child: list()),
        const VerticalDivider(width: 1),
        Expanded(child: pad),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final done = at >= points.length;
    final theme = Theme.of(context);
    Widget tests() => Wrap(
      spacing: 6,
      children: [
        for (final t in Test.values)
          ChoiceChip(
            label: Text(t.label),
            selected: test == t,
            onSelected: (_) => switchTo(t),
          ),
      ],
    );
    Widget body() {
      if (done) {
        return Column(
          children: [
            tests(),
            const SizedBox(height: 16),
            const Text('Nie ma więcej punktów do uzupełnienia.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Wróć do protokołu'),
            ),
          ],
        );
      }
      final c = current;
      final preview = typedPoint();
      final why = preview == null ? <String>[] : explain(widget.p, preview);
      final limit = widget.p.assessCircuit(c).zsMax;
      final was = previousPoint(widget.p, c, older);
      final odd = switch (test) {
        _ when preview == null => null,
        Test.loop => unusualZs(widget.p, preview, previous: was?.zs),
        Test.rcd => unusualRcd(
          widget.p,
          preview,
          previous: previousPoint(widget.p, c, older, Reading.rcd),
        ),
        Test.insulation => unusualIso(
          widget.p,
          preview,
          previous: previousPoint(widget.p, c, older, Reading.insulation),
        ),
        Test.continuity => null,
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!short) ...[tests(), const SizedBox(height: 8)],
          LinearProgressIndicator(value: at / points.length),
          const SizedBox(height: 8),
          Text(
            '${at + 1} z ${points.length}   ${placeName(c.level, c.room)}',
            style: theme.textTheme.bodySmall,
          ),
          Text(
            c.name.isEmpty ? 'Punkt bez nazwy' : c.name,
            style: short
                ? theme.textTheme.titleMedium
                : theme.textTheme.headlineSmall,
          ),
          Text(switch (test) {
            Test.loop =>
              'Zabezpieczenie '
                  '${protectionLabel(c.type, formatNumber(c.amps ?? c.ia))}',
            Test.rcd => 'RCD ${c.rcdMa} mA typ ${c.rcdType}',
            Test.insulation => 'Próba ${c.testVoltage} V',
            Test.continuity => 'Ciągłość przewodu ochronnego',
          }),
          SizedBox(height: short ? 8 : 12),
          field(value, switch (test) {
            Test.loop => 'Zs [Ω]',
            Test.rcd => 'Czas zadziałania [ms]',
            Test.insulation => 'Wszystkie pary [MΩ], np. >999',
            Test.continuity => 'R PE [Ω]',
          }, first: true),
          // wstawia tylko do pola; zapis dopiero po „Dalej”
          if (test == Test.insulation)
            QuickPicks(const ['>999', '>500', '>200', '>'], (v) {
              setState(() => value.text = v);
              focus.requestFocus();
            }, label: 'Odczyt'),
          if (test == Test.rcd) ...[
            const SizedBox(height: 10),
            field(second, 'Prąd zadziałania [mA]'),
          ],
          const SizedBox(height: 8),
          if (test == Test.loop && preview?.zs != null && limit != null)
            gauge(preview!.zs!, limit)
          else if (test == Test.loop && limit != null)
            Text('Dopuszczalnie ${formatNumber(limit, 3)} Ω'),
          if (why.isNotEmpty)
            Text(
              why.join('; '),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          if (test == Test.loop && was != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Poprzednie badanie: Zs ${formatNumber(was.zs, 3)} Ω '
                '(tylko do podglądu)',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (odd != null) warning(odd),
        ],
      );
    }

    Widget narrow(Widget child) => Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: child,
      ),
    );

    Widget list() {
      final byId = {for (final c in widget.p.circuits) c.id: c};
      return ListView(
        padding: const EdgeInsets.all(8),
        children: [
          for (final (i, id) in points.indexed)
            if (byId[id] case final c?)
              ListTile(
                dense: true,
                selected: i == at,
                selectedTileColor: theme.colorScheme.secondaryContainer,
                leading: Text('${i + 1}'),
                title: Text(c.name.isEmpty ? 'Punkt bez nazwy' : c.name),
                subtitle: Text(placeName(c.level, c.room)),
                trailing: QuickEntry.waiting(widget.p, test).contains(id)
                    ? null
                    : const Icon(Icons.check),
                onTap: () => go(i),
              ),
        ],
      );
    }

    final screen = Scaffold(
      appBar: AppBar(
        title: Text(test.label),
        actions: [
          if (short)
            PopupMenuButton<Test>(
              tooltip: 'Inne badanie',
              icon: const Icon(Icons.swap_horiz),
              onSelected: switchTo,
              itemBuilder: (_) => [
                for (final t in Test.values)
                  PopupMenuItem(value: t, child: Text(t.label)),
              ],
            ),
          IconButton(
            // zakładki badań nazywają się jak rozdziały instrukcji
            onPressed: () =>
                InstructionsScreen.show(context, widget.app, test.name),
            icon: const Icon(Icons.menu_book_outlined),
            tooltip: 'Jak zmierzyć',
          ),
        ],
      ),
      body: entry(
        context,
        list,
        Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(short ? 8 : 16),
                  child: narrow(
                    // nowy punkt wjeżdża z boku
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(.08, 0),
                            end: Offset.zero,
                          ).animate(a),
                          child: child,
                        ),
                      ),
                      // stary punkt znika od razu: pola mają wspólne kontrolery
                      layoutBuilder: (child, _) => child!,
                      child: KeyedSubtree(
                        key: ValueKey('${test.name} $at'),
                        child: body(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (!done)
              SafeArea(
                top: false,
                child: narrow(
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (usesKeypad) Keypad(key),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            IconButton.outlined(
                              onPressed: at == 0 ? null : () => go(at - 1),
                              icon: const Icon(Icons.arrow_back),
                              tooltip: 'Poprzedni punkt',
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () => go(at + 1),
                              child: const Text('Pomiń'),
                            ),
                            const Spacer(),
                            FilledButton(
                              onPressed: typedPoint() == null ? null : enter,
                              child: const Text('Dalej'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
          if (at < points.length) go(at + 1);
        },
      },
      child: screen,
    );
  }
}
