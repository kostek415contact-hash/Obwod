import 'package:flutter/material.dart';
import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:flutter/services.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/protocols/data/history.dart';
import 'package:obwod/modules/protocols/data/rcd_split.dart';
import 'package:obwod/modules/protocols/data/shared.dart';
import 'package:obwod/modules/protocols/ui/keypad.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/test_kind.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';
import 'package:obwod/modules/protocols/ui/instructions_screen.dart';

part 'quick_entry_fields.dart';

part 'quick_entry_point.dart';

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

  /// Czego brakuje dla tego badania, w kolejności drzewa. Liczy się to samo,
  /// co przy pustym kółku: także niepełny zestaw par izolacji.
  static List<String> waiting(Protocol p, Test test) => [
    for (final c in p.ordered)
      if (switch (test) {
        Test.loop => c.zs == null && !c.noLoop,
        Test.rcd => c.testsRcd && c.rcdTime == null,
        Test.insulation => p.assessCircuit(c).insulation == Verdict.incomplete,
        Test.continuity => _has(c) && c.pe == null,
      })
        c.id,
  ];

  /// Punkty, których to badanie w ogóle dotyczy.
  static List<String> all(Protocol p, Test test) => [
    for (final c in p.ordered)
      if (switch (test) {
        Test.loop => !c.noLoop || c.zs != null,
        Test.rcd => c.testsRcd,
        Test.insulation => p.assessCircuit(c).insulation != null,
        Test.continuity => _has(c),
      })
        c.id,
  ];

  static bool _has(Circuit c) => !rcdOnly(c) && !isoOnly(c);

  @override
  State<QuickEntry> createState() => _QuickEntryState();
}

class _QuickEntryState extends State<QuickEntry> {
  /// [setState] dla części ekranu w osobnych plikach.
  void update(VoidCallback f) => setState(f);

  late Test test = widget.test;
  late List<String> points = widget.points;
  int at = 0;
  final value = TextEditingController();
  final second = TextEditingController();
  final third = TextEditingController();
  final focus = FocusNode();
  final secondFocus = FocusNode();
  final thirdFocus = FocusNode();

  /// Wcześniejsze badania tego klienta, do podglądu obok nowego odczytu.
  late final older = earlier(widget.p, widget.app.protocols.peek());

  @override
  void initState() {
    super.initState();
    // wybrane badanie bywa już kompletne: od razu to, w którym czegoś brak
    if (points.isEmpty) {
      for (final t in [Test.loop, Test.insulation, Test.rcd]) {
        final open = QuickEntry.waiting(widget.p, t);
        if (open.isEmpty) continue;
        test = t;
        points = open;
        break;
      }
    }
    load();
  }

  @override
  void dispose() {
    value.dispose();
    second.dispose();
    third.dispose();
    thirdFocus.dispose();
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
    third.clear();
    if (at >= points.length) return;
    final c = current;
    switch (test) {
      case Test.loop:
        value.text = formatNumber(c.zs, 3);
      case Test.rcd:
        value.text = formatNumber(c.rcdTime, 3);
        second.text = formatNumber(c.rcdTrip, 3);
        third.text = formatNumber(c.rcdTime5, 0);
      case Test.insulation:
        // przy niepełnym zestawie pole zostaje puste: wynik jednej pary nie
        // może sam przejść na niezmierzone
        final all = c.iso.values.toSet();
        if (missing(c).isEmpty && all.length == 1) value.text = all.single;
      case Test.continuity:
        value.text = formatNumber(c.pe, 3);
    }
  }

  List<String> pairs(Circuit c) =>
      isolationPairs(c.phases, widget.p.networkOf(c), pen: c.pen);

  List<String> missing(Circuit c) => [
    for (final pair in pairs(c))
      if (parseInsulation(c.iso[pair] ?? '') == null) pair,
  ];

  /// Nazwa na ekranie: różnicówka bez nazwy to „RCD2”.
  String titleOf(Circuit c) {
    final name = c.name.isNotEmpty
        ? c.name
        : rcdOnly(c)
        ? 'RCD${rcdNumbers(widget.p.circuits)[c.id]}'
        : 'Punkt bez nazwy';
    return c.symbol.isEmpty ? name : '${c.symbol} · $name';
  }

  /// Poprawianie: wszystkie punkty, także już zmierzone.
  void review() {
    points = QuickEntry.all(widget.p, test);
    go(0);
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
        if (parseNumber(third.text) case final t5?) c.rcdTime5 = t5;
        if (c.rcdTime == null) return null;
      case Test.insulation:
        if (parseInsulation(text) == null) return null;
        // uzupełnia braki; zmierzone pary zmienia dopiero, gdy są wszystkie
        final open = missing(c);
        for (final pair in open.isEmpty ? pairs(c) : open) {
          c.iso[pair] = text;
        }
      case Test.continuity:
        c.pe = parseNumber(text);
        if (c.pe == null) return null;
    }
    return c;
  }

  void go(int to) {
    // nowe pole przejmuje klawiaturę tylko, gdy widzi zmianę kursora: bez
    // tego po „Enter” pisanie trafiało w próżnię
    focus.unfocus();
    secondFocus.unfocus();
    thirdFocus.unfocus();
    setState(() {
      at = to;
      load();
    });
    write();
  }

  /// Kursor do pola wyniku. Kolejny punkt ma nowe pole, więc dopiero po jego
  /// narysowaniu: wcześniejsza prośba przepadała i pisanie się urywało.
  void write() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && at < points.length) focus.requestFocus();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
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

  /// Przy RCD „Enter” przechodzi przez trzy pola, dopiero z ostatniego dalej.
  void after(TextEditingController field) {
    if (test == Test.rcd && field == value) {
      secondFocus.requestFocus();
    } else if (test == Test.rcd && field == second) {
      thirdFocus.requestFocus();
    } else {
      enter();
    }
  }

  void clearValue() => setState(value.clear);
  void putValue(String v) => setState(() => value.text = v);

  /// Niski ekran: klawiatura i wynik muszą się zmieścić razem.
  bool get short => MediaQuery.sizeOf(context).height < 700;

  @override
  Widget build(BuildContext context) {
    final done = at >= points.length;
    Widget narrow(Widget child) => Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: child,
      ),
    );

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
        waitingList,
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
                        child: pointForm(),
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
