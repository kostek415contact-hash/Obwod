import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:obwod/modules/protocols/ui/help.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/tables.dart';

/// Listy kontrolne to oględziny; tabele i opisy to inne pomiary.
bool isInspection(Survey s) => s.isChecklist && !s.table;

/// Krok z oględzinami albo z innymi pomiarami i opisami.
class SurveysTab extends StatelessWidget {
  const SurveysTab(
    this.p, {
    required this.change,
    required this.inspection,
    super.key,
  });
  final bool inspection;
  final Protocol p;
  final void Function(VoidCallback) change;

  Future<void> open(BuildContext context, Survey s) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => SurveyScreen(p, s, change: change)),
  );

  Future<void> add(BuildContext context) async {
    final left = [
      for (final s in surveys)
        if (isInspection(s) == inspection && p.forms[s.id] == null) s,
    ];
    final chosen = await showModalBottomSheet<Survey>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final group in {for (final s in left) s.group}) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Text(
                  group.toUpperCase(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
              ),
              for (final s in left.where((s) => s.group == group))
                Card(
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: ListTile(
                    leading: Icon(
                      s.table
                          ? Icons.table_rows_outlined
                          : s.items.isEmpty
                          ? Icons.description_outlined
                          : Icons.checklist,
                    ),
                    title: Text(s.title),
                    trailing: const Icon(Icons.add),
                    onTap: () => Navigator.pop(context, s),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
    if (chosen == null || !context.mounted) return;
    change(() => p.forms[chosen.id] = '1');
    await open(context, chosen);
  }

  Future<void> remove(BuildContext context, Survey s) async {
    if (!await confirm(context, 'Usunąć „${s.title}” z protokołu?')) return;
    change(
      () =>
          p.forms.removeWhere((k, _) => k == s.id || k.startsWith('${s.id}.')),
    );
  }

  String status(Survey s) => switch (surveyVerdict(p, s)) {
    Verdict.ok => s.table ? 'wszystkie pozytywne' : 'wszystko zgodne',
    Verdict.fail => s.table ? 'są wyniki negatywne' : 'są niezgodności',
    Verdict.incomplete =>
      s.table
          ? 'brakuje pomiarów: ${unrated(p, s)}'
          : 'nieocenione: ${unrated(p, s)}',
    null => 'opis',
  };

  @override
  Widget build(BuildContext context) {
    final added = [
      for (final s in surveysOf(p))
        if (isInspection(s) == inspection) s,
    ];
    final all = surveys.where((s) => isInspection(s) == inspection).length;
    return Narrow(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (added.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                inspection
                    ? 'Listy oględzin i oceny stanu. Dodaj te, które '
                          'dotyczą tego obiektu.'
                    : 'Uziomy, kable, silniki, zasilanie, metryka i inne. '
                          'Pomiary punktów są w kroku „Pomiary”.',
              ),
            ),
          for (final s in added)
            Card(
              child: ListTile(
                leading: Icon(
                  surveyVerdict(p, s) == Verdict.fail
                      ? Icons.cancel
                      : surveyVerdict(p, s) == Verdict.incomplete
                      ? Icons.help
                      : Icons.check_circle,
                ),
                title: Text(s.title),
                subtitle: Text(status(s)),
                onTap: () => open(context, s),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Usuń badanie',
                  onPressed: () => remove(context, s),
                ),
              ),
            ),
          if (added.length < all)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => add(context),
                icon: const Icon(Icons.add),
                label: Text(inspection ? 'Dodaj oględziny' : 'Dodaj badanie'),
              ),
            ),
        ],
      ),
    );
  }
}

class SurveyScreen extends StatefulWidget {
  const SurveyScreen(this.p, this.survey, {required this.change, super.key});
  final Protocol p;
  final Survey survey;
  final void Function(VoidCallback) change;
  @override
  State<SurveyScreen> createState() => _SurveyScreenState();
}

class _SurveyScreenState extends State<SurveyScreen> {
  Protocol get p => widget.p;
  Survey get s => widget.survey;

  /// Odświeża pola po wstawieniu gotowej wartości.
  int picked = 0;

  /// Punkty z otwartym polem uwagi.
  final noted = <String>{};

  void change(VoidCallback update) {
    widget.change(update);
    setState(() {});
  }

  /// Ramki punktów, żeby po ocenie klawiszem przewinąć do następnego.
  final frames = <String, GlobalKey>{};

  /// Klawisze 1, 2, 3 oceniają pierwszy nieoceniony punkt.
  KeyEventResult rateByKey(FocusNode _, KeyEvent event) {
    final rating = const {'1': 'C', '2': 'NC', '3': 'ND'}[event.character];
    if (event is! KeyDownEvent ||
        rating == null ||
        s.table ||
        !s.isChecklist ||
        isTyping()) {
      return KeyEventResult.ignored;
    }
    String? next() => [
      for (final (id, _) in surveyItems(p, s))
        if (p.forms['${s.id}.$id'] == null) '${s.id}.$id',
    ].firstOrNull;
    final key = next();
    if (key == null) return KeyEventResult.handled;
    change(() => p.forms[key] = rating);
    if (frames[next()]?.currentContext case final at?) {
      Scrollable.ensureVisible(at, alignment: .3);
    }
    return KeyEventResult.handled;
  }

  /// Puste wartości nie zostają w protokole.
  void put(String key, String value) =>
      value.isEmpty ? p.forms.remove(key) : p.forms[key] = value;

  Widget input(String key, String label, {int lines = 1}) => TextFormField(
    key: ValueKey('$key#$picked'),
    initialValue: p.forms[key] ?? '',
    minLines: 1,
    maxLines: lines,
    textCapitalization: TextCapitalization.sentences,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    onChanged: (v) => widget.change(() => put(key, v.trim())),
  );

  Widget item(int number, (String, String) entry) {
    final (id, text) = entry;
    final key = '${s.id}.$id';
    final note = p.forms['$key.n'] != null || noted.contains(key);
    final scheme = Theme.of(context).colorScheme;
    final mark = switch (p.forms[key]) {
      'C' => Colors.green,
      'NC' => scheme.error,
      'ND' => scheme.outline,
      _ => null,
    };
    // każdy punkt w osobnej ramce, a pasek pokazuje ocenę
    return Card(
      key: frames.putIfAbsent(key, GlobalKey.new),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: mark ?? Colors.transparent, width: 5),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$number. $text',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final r in ratings.entries)
                  ChoiceChip(
                    label: Text(r.key == 'ND' ? 'nie dot.' : r.value),
                    visualDensity: VisualDensity.compact,
                    selected: p.forms[key] == r.key,
                    selectedColor:
                        (r.key == 'C'
                                ? Colors.green
                                : r.key == 'NC'
                                ? scheme.error
                                : scheme.outline)
                            .withValues(alpha: 0.35),
                    onSelected: (on) => change(() => put(key, on ? r.key : '')),
                  ),
                IconButton(
                  icon: const Icon(Icons.edit_note),
                  tooltip: 'Uwaga do punktu $number',
                  onPressed: () => setState(() => noted.add(key)),
                ),
                if (id.startsWith('own.'))
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Usuń punkt $number',
                    onPressed: () => change(
                      () => p.forms.removeWhere(
                        (k, _) => k == key || k.startsWith('$key.'),
                      ),
                    ),
                  ),
              ],
            ),
            if (note) ...[
              const SizedBox(height: 6),
              input('$key.n', 'Uwaga', lines: 4),
            ],
          ],
        ),
      ),
    );
  }

  /// Jedno świadome dotknięcie zamiast klikania każdego punktu.
  void restOk() => change(() {
    for (final (id, _) in surveyItems(p, s)) {
      p.forms.putIfAbsent('${s.id}.$id', () => 'C');
    }
  });

  Future<void> addItem() async {
    final v = await askFields(context, 'Własny punkt', {'Treść': ''}, lines: 3);
    if (v == null || v[0].isEmpty || !mounted) return;
    change(() => p.forms['${s.id}.own.${newId()}'] = v[0]);
  }

  List<Widget> checklist() => [
    Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: unrated(p, s) == 0 ? null : restOk,
        icon: const Icon(Icons.done_all),
        label: const Text('Pozostałe: zgodne'),
      ),
    ),
    const SizedBox(height: 12),
    for (final (i, entry) in surveyItems(p, s).indexed) item(i + 1, entry),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: addItem,
        icon: const Icon(Icons.add),
        label: const Text('Własny punkt'),
      ),
    ),
    input('${s.id}.remarks', 'Uwagi', lines: 6),
  ];

  List<Widget> form() => [
    if (s.id == 'supply') ...[
      Text('Układ sieci z pomiarów: ${p.usedNetworks.join(', ')}'),
      const SizedBox(height: 12),
    ],
    // na szerszym ekranie dwie kolumny; nagłówki i długie opisy na całość
    LayoutBuilder(
      builder: (context, size) {
        final half = size.maxWidth >= 640 ? (size.maxWidth - 12) / 2 : null;
        return Wrap(
          spacing: 12,
          children: [
            for (final f in s.fields) ...[
              if (f.head.isNotEmpty)
                SizedBox(
                  width: size.maxWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 10),
                    child: Text(
                      f.head,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
              SizedBox(
                width: f.lines > 1 ? size.maxWidth : half ?? size.maxWidth,
                child: block(f),
              ),
            ],
          ],
        );
      },
    ),
  ];

  /// Pole z wyborami; zaznaczony wybór drugim dotknięciem się kasuje.
  Widget block(SurveyField f) {
    final key = '${s.id}.${f.key}';
    // w opisach kilkuliniowych wybory się dopisują
    List<String> parts() =>
        (p.forms[key] ?? '').split(', ').where((v) => v.isNotEmpty).toList();
    bool on(String v) => f.lines > 1 ? parts().contains(v) : p.forms[key] == v;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        input(key, f.label, lines: f.lines),
        if (f.picks.isNotEmpty)
          QuickPicks(f.picks, (v) {
            change(() {
              put(
                key,
                f.lines > 1
                    ? (on(v) ? (parts()..remove(v)) : [...parts(), v]).join(
                        ', ',
                      )
                    : on(v)
                    ? ''
                    : v,
              );
              picked++;
            });
          }, selected: on),
        const SizedBox(height: 10),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: rateByKey,
    child: Scaffold(
      appBar: AppBar(
        title: Text(s.title, maxLines: 2, style: const TextStyle(fontSize: 16)),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          // arkusz potrzebuje całej szerokości
          constraints: BoxConstraints(
            maxWidth: s.table && s.id != 'earth' ? 1600 : 760,
          ),
          // zwykła kolumna: punkty poza ekranem też zachowują wpisany tekst
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: s.table
                  ? [
                      MeasureRows(p, s.id, change: widget.change),
                      const SizedBox(height: 14),
                      ...form(),
                    ]
                  : s.isChecklist
                  ? checklist()
                  : form(),
            ),
          ),
        ),
      ),
    ),
  );
}
