import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/jobs/ui/job_editor.dart';
import 'package:obwod/modules/jobs/ui/job_list.dart';
import 'package:obwod/modules/jobs/data/jobs.dart';

const _months = [
  'Styczeń',
  'Luty',
  'Marzec',
  'Kwiecień',
  'Maj',
  'Czerwiec',
  'Lipiec',
  'Sierpień',
  'Wrzesień',
  'Październik',
  'Listopad',
  'Grudzień',
];

/// Kalendarz zleceń: miesiąc, zlecenia wybranego dnia i zaległe.
class JobsScreen extends StatefulWidget {
  const JobsScreen(this.app, {super.key});
  final AppData app;
  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  DateTime day = DateTime.now();

  void refresh() {
    if (mounted) setState(() {});
  }

  void move(int months) => setState(() {
    final first = DateTime(day.year, day.month + months);
    final last = DateTime(first.year, first.month + 1, 0).day;
    day = DateTime(first.year, first.month, day.day.clamp(1, last));
  });

  /// Na szerokim ekranie kratki są wysokie i pokazują nazwy zleceń.
  Widget grid(Set<int> busy, [Map<int, List<String>> names = const {}]) {
    final tall = names.isNotEmpty || MediaQuery.sizeOf(context).width >= 1000;
    final theme = Theme.of(context);
    final first = DateTime(day.year, day.month);
    final days = DateTime(day.year, day.month + 1, 0).day;
    final today = dayStart(DateTime.now());
    Widget cell(int number) {
      final date = DateTime(day.year, day.month, number);
      final start = dayStart(date);
      final selected = number == day.day;
      return InkWell(
        onTap: () => setState(() => day = date),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: tall ? 92 : 42,
          margin: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            color: selected ? theme.colorScheme.primary : null,
            border: start == today
                ? Border.all(color: theme.colorScheme.primary)
                : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: tall
                ? MainAxisAlignment.start
                : MainAxisAlignment.center,
            children: [
              Text(
                '$number',
                style: TextStyle(
                  color: selected ? theme.colorScheme.onPrimary : null,
                ),
              ),
              if (tall)
                for (final name in (names[start] ?? const []).take(3))
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected ? theme.colorScheme.onPrimary : null,
                    ),
                  ),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: !busy.contains(start)
                      ? Colors.transparent
                      : selected
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final cells = [
      for (var i = 1; i < first.weekday; i++) const SizedBox(),
      for (var n = 1; n <= days; n++) cell(n),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox());
    }
    return Column(
      children: [
        Row(
          children: [
            for (final name in ['pn', 'wt', 'śr', 'cz', 'pt', 'so', 'nd'])
              Expanded(
                child: Center(
                  child: Text(name, style: theme.textTheme.labelSmall),
                ),
              ),
          ],
        ),
        for (var i = 0; i < cells.length; i += 7)
          Row(
            children: [
              for (final c in cells.sublist(i, i + 7)) Expanded(child: c),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final jobs = visibleJobs(app);
    final selected = dayStart(day);
    final today = dayStart(DateTime.now());
    final ofDay = jobs.where((j) => j.day == selected).toList();
    final late = jobs.where((j) => !j.done && j.day < today).toList();
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final busy = {
      for (final j in jobs)
        if (!j.done) j.day,
    };
    final names = <int, List<String>>{};
    for (final j in jobs) {
      final client = app.clients.byId(j.clientId)?.title ?? '';
      (names[j.day] ??= []).add(
        [
          j.time,
          client.isEmpty ? j.title : client,
        ].where((s) => s.isNotEmpty).join(' '),
      );
    }
    final month = Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Poprzedni miesiąc',
          onPressed: () => move(-1),
        ),
        Expanded(
          child: Text(
            '${_months[day.month - 1]} ${day.year}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        TextButton(
          onPressed: () => setState(() => day = DateTime.now()),
          child: const Text('Dziś'),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          tooltip: 'Następny miesiąc',
          onPressed: () => move(1),
        ),
      ],
    );
    final ofSelected = <Widget>[
      if (ofDay.isEmpty)
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text('Brak zleceń w tym dniu.'),
        ),
      for (final j in ofDay) JobTile(app, j, onChanged: refresh),
      if (late.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Text(
            'Zaległe',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final j in late)
          JobTile(app, j, onChanged: refresh, showDay: true),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Zlecenia')),
      bottomNavigationBar: canPlan(app)
          ? ActionBar([
              BarAction('Nowe zlecenie', () async {
                await openJob(context, app, Job(day: selected));
                refresh();
              }, accent: true),
            ])
          : null,
      body: wide
          ? Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ListView(children: [month, grid(busy, names)]),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(width: 380, child: ListView(children: ofSelected)),
                ],
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                  children: [month, grid(busy), const Divider(), ...ofSelected],
                ),
              ),
            ),
    );
  }
}
