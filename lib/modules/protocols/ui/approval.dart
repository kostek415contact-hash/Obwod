import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/ui/protocol_qr.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';

/// Czy ta osoba może teraz zmieniać protokół.
bool isLocked(AppData app, Protocol p) =>
    p.approved || (p.submitted && !app.access.approves);

String _who(AppData app) =>
    app.sync.personName.isNotEmpty ? app.sync.personName : app.sync.email;

String _stamp(Protocol p) {
  final at = int.tryParse(p.text('stateAt'));
  return [
    p.text('stateBy'),
    if (at != null) formatDay(at),
  ].where((s) => s.isNotEmpty).join(', ');
}

Future<String?> _askNote(BuildContext context) async {
  final text = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Co trzeba poprawić?'),
      content: TextField(
        controller: text,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Anuluj'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, text.text.trim()),
          child: const Text('Zwróć'),
        ),
      ],
    ),
  );
  text.dispose();
  return result;
}

/// Stan protokołu i przyciski: oddanie, zatwierdzenie, zwrot, odblokowanie.
class ApprovalCard extends StatelessWidget {
  const ApprovalCard(this.app, this.p, {required this.change, super.key});
  final AppData app;
  final Protocol p;
  final void Function(VoidCallback) change;

  Future<void> approve(BuildContext context) async {
    final missing = gaps(p).length;
    if (!await confirm(
      context,
      '${missing == 0 ? '' : 'Braki w protokole: $missing. '}'
      'Zatwierdzić? Potem nie da się nic zmienić bez cofnięcia zatwierdzenia.',
    )) {
      return;
    }
    change(() => p.mark('approved', _who(app)));
  }

  @override
  Widget build(BuildContext context) {
    final approves = app.access.approves;
    final note = p.text('stateNote');
    final (icon, title, about) = p.approved
        ? (Icons.lock, 'Zatwierdzony', _stamp(p))
        : p.submitted
        ? (Icons.hourglass_top, 'Czeka na sprawdzenie', _stamp(p))
        : note.isNotEmpty
        ? (Icons.undo, 'Zwrócony do poprawy', '$note\n${_stamp(p)}')
        : (Icons.edit_note, 'Roboczy', 'Można jeszcze zmieniać.');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon),
              title: Text(title),
              subtitle: Text(about),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!p.approved && approves)
                  FilledButton.icon(
                    onPressed: () => approve(context),
                    icon: const Icon(Icons.verified),
                    label: const Text('Zatwierdź'),
                  ),
                if (!p.approved && !p.submitted && !approves)
                  FilledButton.icon(
                    onPressed: () =>
                        change(() => p.mark('submitted', _who(app))),
                    icon: const Icon(Icons.send),
                    label: const Text('Oddaj do sprawdzenia'),
                  ),
                if (p.submitted && approves)
                  OutlinedButton(
                    onPressed: () async {
                      final why = await _askNote(context);
                      if (why == null) return;
                      change(
                        () => p.mark(
                          '',
                          _who(app),
                          note: why.isEmpty ? 'bez opisu' : why,
                        ),
                      );
                    },
                    child: const Text('Zwróć do poprawy'),
                  ),
                if (p.submitted && !approves)
                  OutlinedButton(
                    onPressed: () => change(() => p.mark('', _who(app))),
                    child: const Text('Wycofaj i popraw'),
                  ),
                if (p.approved && approves)
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (!await confirm(context, 'Cofnąć zatwierdzenie?')) {
                        return;
                      }
                      change(() => p.mark('', _who(app)));
                    },
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Cofnij zatwierdzenie'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Zablokowany protokół: tylko podgląd i PDF.
class LockedProtocol extends StatelessWidget {
  const LockedProtocol(
    this.app,
    this.p, {
    required this.change,
    required this.onPdf,
    super.key,
  });
  final AppData app;
  final Protocol p;
  final void Function(VoidCallback) change;
  final VoidCallback onPdf;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Protokół'),
      actions: [
        IconButton(
          onPressed: () => showProtocolQr(context, app, p),
          icon: const Icon(Icons.qr_code_2),
          tooltip: 'Kod QR',
        ),
        IconButton(
          onPressed: onPdf,
          icon: const Icon(Icons.picture_as_pdf),
          tooltip: 'PDF',
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            ApprovalCard(app, p, change: change),
            ListTile(
              title: Text(
                [p.number, p.title].where((s) => s.isNotEmpty).join('  '),
              ),
              subtitle: Text(
                [
                  app.clients.byId(p.clientId)?.title ?? '',
                  p.place,
                  'punktów: ${p.circuits.length}, ${p.verdict.label}',
                ].where((s) => s.isNotEmpty).join('\n'),
              ),
            ),
            for (final c in p.ordered)
              () {
                final verdict = assess(
                  c,
                  network: p.networkOf(c),
                  u0: p.u0,
                  strict: p.strict,
                ).verdict;
                return ListTile(
                  dense: true,
                  leading: Icon(
                    verdictIcon(verdict),
                    color: verdictColor(verdict),
                  ),
                  title: Text(
                    [c.symbol, c.name].where((s) => s.isNotEmpty).join(' '),
                  ),
                  subtitle: Text(
                    [
                      c.building,
                      c.floor,
                      c.room,
                    ].where((s) => s.isNotEmpty).join(', '),
                  ),
                );
              }(),
          ],
        ),
      ),
    ),
  );
}
