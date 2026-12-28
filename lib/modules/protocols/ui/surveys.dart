import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

/// Zakładka „Badania”: oględziny, ocena stanu i opisy dokładane do protokołu.
class SurveysTab extends StatelessWidget {
  const SurveysTab(this.p, {required this.change, super.key});
  final Protocol p;
  final void Function(VoidCallback) change;

  Future<void> open(BuildContext context, Survey s) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => SurveyScreen(p, s, change: change)),
  );

  Future<void> add(BuildContext context) async {
    final left = [
      for (final s in surveys)
        if (p.forms[s.id] == null) s,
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
    final added = surveysOf(p);
    return Narrow(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (added.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Pomiary punktów są w zakładce „Pomiary”. Tutaj dodasz '
                'oględziny, uziemienia, ocenę stanu technicznego, '
                'charakterystykę zasilania i metrykę odgromową.',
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
          if (added.length < surveys.length)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => add(context),
                icon: const Icon(Icons.add),
                label: const Text('Dodaj badanie'),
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

  Widget earthField(
    EarthRow r,
    String field,
    String label, {
    bool number = true,
  }) => TextFormField(
    key: ValueKey('${r.id}.$field#$picked'),
    initialValue: r.get(field),
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    inputFormatters: number
        ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
        : null,
    decoration: InputDecoration(labelText: label, isDense: true),
    // ocena pod polami liczy się od razu
    onChanged: (v) => change(() => r.set(field, v.trim())),
  );

  Widget earthCard(int number, EarthRow r) {
    final verdict = r.verdict;
    final color = switch (verdict) {
      Verdict.ok => Colors.green,
      Verdict.fail => Theme.of(context).colorScheme.error,
      Verdict.incomplete => Theme.of(context).colorScheme.outline,
    };
    return Card(
      key: ValueKey(r.id),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: color, width: 5)),
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: earthField(
                    r,
                    'name',
                    'Uziom $number: nazwa lub miejsce',
                    number: false,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Usuń uziom $number',
                  onPressed: () async {
                    if (!await confirm(context, 'Usunąć uziom $number?')) {
                      return;
                    }
                    change(
                      () => p.forms.removeWhere(
                        (k, _) => k.startsWith('${EarthRow.prefix}${r.id}.'),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: earthField(r, 'r', 'RE [Ω]')),
                const SizedBox(width: 8),
                Expanded(child: earthField(r, 'kp', 'Kp')),
                const SizedBox(width: 8),
                Expanded(child: earthField(r, 'ra', 'Ra [Ω]')),
              ],
            ),
            QuickPicks(
              const ['10', '30', '100'],
              (v) => change(() {
                r.set('ra', v);
                picked++;
              }),
              label: 'Ra',
            ),
            Text(
              r.corrected == null
                  ? 'Wpisz RE i Kp.'
                  : 'R = RE × Kp = ${formatNumber(r.corrected)} Ω'
                        '${verdict == Verdict.incomplete ? '' : ' · ocena ${verdict.label}'}',
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> earthTable() => [
    for (final (i, r) in earthRows(p).indexed) earthCard(i + 1, r),
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        onPressed: () => change(() => addEarthRow(p, newId())),
        icon: const Icon(Icons.add),
        label: const Text('Dodaj uziom'),
      ),
    ),
    const SizedBox(height: 14),
    ...form(),
  ];

  List<Widget> form() => [
    if (s.id == 'supply') ...[
      Text('Układ sieci z pomiarów: ${p.usedNetworks.join(', ')}'),
      const SizedBox(height: 12),
    ],
    for (final f in s.fields) ...[
      if (f.head.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 10),
          child: Text(f.head, style: Theme.of(context).textTheme.titleMedium),
        ),
      input('${s.id}.${f.key}', f.label, lines: f.lines),
      if (f.picks.isNotEmpty)
        QuickPicks(f.picks, (v) {
          change(() {
            final key = '${s.id}.${f.key}';
            final old = p.forms[key];
            // w opisach kilkuliniowych wybory się dopisują
            put(
              key,
              f.lines > 1 && old != null && !old.contains(v) ? '$old, $v' : v,
            );
            picked++;
          });
        }),
      const SizedBox(height: 10),
    ],
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(s.title, maxLines: 2, style: const TextStyle(fontSize: 16)),
    ),
    body: Narrow(
      // zwykła kolumna: punkty poza ekranem też zachowują wpisany tekst
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: s.table
              ? earthTable()
              : s.isChecklist
              ? checklist()
              : form(),
        ),
      ),
    ),
  );
}
