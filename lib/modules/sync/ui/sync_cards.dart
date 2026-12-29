import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/modules/server/ui/pairing_screen.dart';
import 'package:obwod/modules/sync/data/api.dart';
import 'package:obwod/modules/sync/ui/change_words.dart';
import 'package:obwod/modules/sync/ui/net_frame.dart';
import 'package:obwod/modules/users/data/devices.dart';
import 'package:obwod/modules/users/ui/devices_screen.dart';

void _open(BuildContext context, Widget screen) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

/// Skrócona lista urządzeń; pełna z nazwiskami na osobnym ekranie.
class DevicesCard extends StatefulWidget {
  const DevicesCard(this.app, {super.key});
  final AppData app;
  @override
  State<DevicesCard> createState() => _DevicesCardState();
}

class _DevicesCardState extends State<DevicesCard> {
  List<Device> mine = const [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final sync = widget.app.sync;
    try {
      final all = await DeviceRepo(sync.api).all();
      if (mounted) {
        setState(
          () => mine = [
            for (final d in all)
              if (d.user == sync.userId) d,
          ],
        );
      }
    } catch (_) {
      // bez sieci zostają same przyciski
    }
  }

  @override
  Widget build(BuildContext context) => NetCard('Urządzenia', [
    for (final d in mine.take(5))
      NetRow(
        '${d.name}${d.device == widget.app.sync.device ? ' (to)' : ''}',
        d.seen == null ? '' : formatDay(d.seen!.millisecondsSinceEpoch),
      ),
    const SizedBox(height: 8),
    OutlinedButton(
      onPressed: () => _open(context, PairingScreen(widget.app)),
      child: const Text('Dodaj urządzenie kodem QR'),
    ),
    OutlinedButton(
      onPressed: () =>
          _open(context, DevicesScreen(widget.app, signOutMine: true)),
      child: const Text('Wyloguj wszystkie moje urządzenia'),
    ),
    TextButton(
      onPressed: () => _open(context, DevicesScreen(widget.app)),
      child: const Text('Urządzenia i hasło'),
    ),
    const Text(
      'Zgubiony telefon: nowe hasło wylogowuje wszystkie urządzenia tej osoby. '
      'Dane na zgubionym zostają, chroni je blokada.',
    ),
  ]);
}

/// Jakim adresem program łączy się z serwerem i jak działa poza domem.
class WhereCard extends StatelessWidget {
  const WhereCard(this.server, {super.key});
  final String server;

  String get kind {
    final uri = Uri.tryParse(server);
    if (uri == null || uri.host.isEmpty) return '';
    if (uri.scheme == 'https') return 'Łączysz się przez HTTPS.';
    if (uri.host.startsWith('100.') || uri.host.endsWith('.ts.net')) {
      return 'Łączysz się adresem sieci VPN.';
    }
    return isLocalHost(uri.host) ? 'Łączysz się adresem sieci domowej.' : '';
  }

  @override
  Widget build(BuildContext context) => NetCard('Poza domem', [
    if (kind.isNotEmpty) Text(kind),
    const Text(
      'Adres domowy działa w domu i przez VPN (WireGuard, Tailscale, '
      'MikroTik). Poza nimi tylko HTTPS. Serwera nie wystawiaj wprost do '
      'internetu.',
    ),
    TextButton(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Jak to ustawić'),
          content: const SingleChildScrollView(
            child: Text(
              '1. Włącz VPN do domu: na MikroTiku „Back To Home” albo '
              'WireGuard, na innych routerach WireGuard lub Tailscale.\n\n'
              '2. Na telefonie włącz ten VPN, gdy jesteś poza domem. Adres '
              'serwera w programie zostaje bez zmian.\n\n'
              '3. Nie przekierowuj portu 8090 ani 8006 na routerze.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Zamknij'),
            ),
          ],
        ),
      ),
      child: const Text('Jak to ustawić'),
    ),
  ]);
}

/// Kilka ostatnich zmian i droga do pełnej historii.
class HistoryCard extends StatelessWidget {
  const HistoryCard(this.app, {required this.open, super.key});
  final AppData app;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final latest = [
      for (final c in app.sync.recentChanges(200))
        if (worthShowing(c) && seen.add('${c.kind}|${c.rid}')) c,
    ].take(4);
    return NetCard('Historia zmian', [
      for (final c in latest)
        NetRow(
          '${changeWhen(c)} · ${changeWho(app, c)}',
          '${kindNames[c.kind] ?? c.kind}: ${recordName(app, c.kind, c.rid)}',
        ),
      if (latest.isEmpty) const Text('Nie ma jeszcze zmian.'),
      TextButton(onPressed: open, child: const Text('Pokaż całą')),
    ]);
  }
}
