import 'package:flutter/material.dart';

import 'package:obwod/core/util/dates.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/ui/contact.dart';
import 'package:obwod/modules/jobs/ui/job_editor.dart';
import 'package:obwod/modules/jobs/data/jobs.dart';

/// Zlecenia widoczne na tym koncie.
List<Job> visibleJobs(AppData app) => [
  for (final j in app.jobs.all())
    if (app.access.can('job.all') || j.worker == app.sync.email) j,
];

/// Wiersz zlecenia; [showDay] dla list obejmujących różne dni.
class JobTile extends StatelessWidget {
  const JobTile(
    this.app,
    this.job, {
    super.key,
    required this.onChanged,
    this.showDay = false,
  });
  final AppData app;
  final Job job;
  final VoidCallback onChanged;
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final client = app.clients.byId(job.clientId);
    final details = [
      if (showDay) formatDay(job.day),
      job.time,
      client?.title ?? '',
      // sam początek adresu mieści się w wierszu
      if (app.access.can('job.all')) job.worker.split('@').first,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Card(
      child: ListTile(
        leading: Checkbox(
          value: job.done,
          onChanged: app.sync.role == 'viewer'
              ? null
              : (v) {
                  app.jobs.save(job..done = v ?? false);
                  onChanged();
                },
        ),
        title: Text(
          job.title,
          style: job.done
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: details.isEmpty ? null : Text(details),
        trailing: client == null ? null : ContactButtons(client, compact: true),
        onTap: () async {
          await openJob(context, app, job);
          onChanged();
        },
      ),
    );
  }
}

/// Kto może, edytuje; pozostali tylko czytają.
Future<void> openJob(BuildContext context, AppData app, Job job) async {
  if (canPlan(app) &&
      (app.access.can('job.all') || job.worker == app.sync.email)) {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => JobEditor(app, job)),
    );
    return;
  }
  final client = app.clients.byId(job.clientId);
  await showMessage(
    context,
    job.title,
    [
      '${formatDay(job.day)} ${job.time}'.trim(),
      if (client != null) ...[client.title, client.fullAddress, client.phone],
      job.note,
    ].where((s) => s.isNotEmpty).join('\n'),
  );
}
