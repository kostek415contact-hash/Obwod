import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:obwod/modules/protocols/ui/help.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/database.dart';
import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/core/ui/quick_picks.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/instructions.dart';
import 'package:obwod/modules/protocols/data/supply_hints.dart';
import 'package:obwod/modules/protocols/ui/instructions_screen.dart';
import 'package:obwod/modules/protocols/ui/step_rail.dart';
import 'package:obwod/modules/protocols/ui/tables.dart';

part 'survey_screen.dart';

/// Listy kontrolne to oględziny; tabele i opisy to inne pomiary.
bool isInspection(Survey s) => s.isChecklist && !s.table;

/// Krok z oględzinami albo z innymi pomiarami i opisami.
class SurveysTab extends StatefulWidget {
  const SurveysTab(
    this.p, {
    required this.change,
    required this.inspection,
    this.older = const [],
    this.app,
    super.key,
  });
  final bool inspection;

  /// Bez tego nie ma przycisku „Jak zmierzyć”.
  final AppData? app;

  /// Wcześniejsze protokoły do podpowiedzi w opisach.
  final Iterable<Protocol> older;
  final Protocol p;
  final void Function(VoidCallback) change;

  @override
  State<SurveysTab> createState() => _SurveysTabState();
}

class _SurveysTabState extends State<SurveysTab> {
  Protocol get p => widget.p;
  bool get inspection => widget.inspection;
  void change(VoidCallback update) => widget.change(update);

  /// Na szerokim ekranie: badanie otwarte obok listy.
  String? chosen;

  bool get wide => MediaQuery.sizeOf(context).width >= railFrom;

  Future<void> open(BuildContext context, Survey s) async {
    if (wide) {
      setState(() => chosen = s.id);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SurveyScreen(
          p,
          s,
          change: change,
          older: widget.older,
          app: widget.app,
        ),
      ),
    );
  }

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
    final shown =
        added.where((s) => s.id == chosen).firstOrNull ?? added.firstOrNull;
    final list = ListView(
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
              selected: wide && s == shown,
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
    );
    if (!wide || shown == null) return Narrow(child: list);
    return Row(
      children: [
        SizedBox(width: 320, child: list),
        const VerticalDivider(width: 1),
        Expanded(
          child: SurveyScreen(
            p,
            shown,
            change: change,
            older: widget.older,
            app: widget.app,
            embedded: true,
            key: ValueKey(shown.id),
          ),
        ),
      ],
    );
  }
}
