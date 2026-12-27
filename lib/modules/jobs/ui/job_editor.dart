import 'package:flutter/material.dart';

import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/ui/client_picker.dart';
import 'package:obwod/modules/users/data/users.dart';
import 'package:obwod/modules/jobs/data/jobs.dart';

/// Zlecenia zakłada i przydziela właściciel; bez serwera każdy.
bool canPlan(AppData app) => app.sync.role.isEmpty || app.sync.role == 'owner';

class JobEditor extends StatefulWidget {
  const JobEditor(this.app, this.job, {super.key});
  final AppData app;
  final Job job;
  @override
  State<JobEditor> createState() => _JobEditorState();
}

class _JobEditorState extends State<JobEditor> {
  Job get job => widget.job;
  late final exists = widget.app.jobs.all().any((j) => j.id == job.id);
  late final title = TextEditingController(text: job.title);
  late final time = TextEditingController(text: job.time);
  late final note = TextEditingController(text: job.note);
  late int day = job.day;
  late String? clientId = job.clientId;
  late String worker = job.worker;
  late List<String> workers = widget.app.settings
      .get('sync.workers')
      .split('\n')
      .where((e) => e.isNotEmpty)
      .toList();
  String? error;

  @override
  void initState() {
    super.initState();
    exists; // przed pierwszym zapisem
    loadWorkers();
  }

  /// Lista kont z serwera; bez połączenia zostaje ostatnio pobrana.
  Future<void> loadWorkers() async {
    if (!widget.app.sync.loggedIn) return;
    try {
      final all = await UserRepo(widget.app.sync.api).all();
      final emails = [
        for (final u in all)
          if (u.role == 'worker') u.email,
      ];
      widget.app.settings.set('sync.workers', emails.join('\n'));
      if (mounted) setState(() => workers = emails);
    } catch (_) {
      // brak sieci
    }
  }

  @override
  void dispose() {
    title.dispose();
    time.dispose();
    note.dispose();
    super.dispose();
  }

  void save() {
    final hour = parseTime(time.text);
    if (title.text.trim().isEmpty || hour == null) {
      setState(
        () => error = hour == null
            ? 'Godzina w postaci 8:30.'
            : 'Wpisz, co jest do zrobienia.',
      );
      return;
    }
    final previous = job.worker;
    job
      ..title = title.text.trim()
      ..time = hour
      ..note = note.text.trim()
      ..day = day
      ..clientId = clientId
      ..worker = worker;
    if (exists) {
      widget.app.jobs.replace(job, previousWorker: previous);
    } else {
      widget.app.jobs.save(job);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.app.clients.byId(clientId);
    const border = OutlineInputBorder();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Zlecenie'),
        actions: [
          if (exists)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Usuń zlecenie',
              onPressed: () async {
                if (!await confirm(context, 'Usunąć to zlecenie?')) return;
                widget.app.jobs.delete(job.id);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              TextField(
                controller: title,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Co do zrobienia',
                  border: border,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(client?.name ?? 'Wybierz klienta'),
                onTap: () async {
                  final choice = await pickClient(
                    context,
                    widget.app,
                    allowNone: clientId != null,
                  );
                  if (choice != null && mounted) {
                    setState(() => clientId = choice.client?.id);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.event_outlined),
                title: Text(formatDay(day)),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime.fromMillisecondsSinceEpoch(day),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() => day = dayStart(picked));
                  }
                },
              ),
              TextField(
                controller: time,
                keyboardType: TextInputType.datetime,
                decoration: const InputDecoration(
                  labelText: 'Godzina (opcjonalnie)',
                  border: border,
                ),
              ),
              const SizedBox(height: 12),
              Text('Pracownik', style: Theme.of(context).textTheme.titleSmall),
              Wrap(
                spacing: 8,
                children: [
                  for (final email in {'', ...workers, worker})
                    ChoiceChip(
                      label: Text(email.isEmpty ? 'nikt' : email),
                      selected: worker == email,
                      onSelected: (_) => setState(() => worker = email),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                minLines: 3,
                maxLines: 8,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Uwagi',
                  alignLabelWithHint: true,
                  border: border,
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(onPressed: save, child: const Text('Zapisz')),
            ],
          ),
        ),
      ),
    );
  }
}
