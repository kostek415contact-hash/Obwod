import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/sheets.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/server/data/proxmox.dart';
import 'package:obwod/modules/server/data/pve_store.dart';
import 'package:obwod/modules/server/data/server_status.dart';
import 'package:obwod/modules/server/ui/new_server_screen.dart';
import 'package:obwod/modules/sync/ui/net_frame.dart';

/// Kontener, obciążenie, migawki i token dostępu.
class ProxmoxCards extends StatefulWidget {
  const ProxmoxCards(this.app, {super.key, this.open});
  final AppData app;

  /// Podmieniane w testach.
  final Proxmox Function(PveConfig)? open;

  @override
  State<ProxmoxCards> createState() => _ProxmoxCardsState();
}

class _ProxmoxCardsState extends State<ProxmoxCards> {
  final code = TextEditingController();
  final container = TextEditingController();
  Proxmox? pve;
  PveStatus? status;
  List<PveSnapshot> snapshots = const [];
  String busy = '';
  String error = '';

  @override
  void initState() {
    super.initState();
    connect();
  }

  @override
  void dispose() {
    code.dispose();
    container.dispose();
    super.dispose();
  }

  void connect() {
    final config = loadPve(widget.app);
    pve = config == null
        ? null
        : (widget.open?.call(config) ?? Proxmox(config));
    status = null;
    snapshots = const [];
    if (pve != null) run('Łączę z Proxmoksem…', () async {});
  }

  /// Wykonuje [action] i odczytuje stan na nowo.
  Future<void> run(String label, Future<void> Function() action) async {
    final server = pve;
    if (server == null) return;
    setState(() {
      busy = label;
      error = '';
    });
    try {
      await action();
    } catch (e) {
      error = describeError(e);
    }
    try {
      status = await server.status();
      snapshots = await server.snapshots();
    } catch (e) {
      if (error.isEmpty) error = describeError(e);
    }
    if (mounted) setState(() => busy = '');
  }

  Future<void> save() async {
    setState(() => error = '');
    try {
      await savePve(widget.app, PveConfig.parse(code.text));
      code.clear();
      if (mounted) setState(connect);
    } catch (e) {
      if (mounted) setState(() => error = describeError(e));
    }
  }

  Future<void> ask(
    String question,
    String label,
    Future<void> Function() action,
  ) async {
    if (await confirm(context, question) && mounted) await run(label, action);
  }

  Future<void> resize(PveStatus s) async {
    var cores = s.cores < 1 ? 1 : s.cores;
    var memory = s.maxMemory >> 20;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: const Text('Przydział dla kontenera'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: cores,
                decoration: const InputDecoration(labelText: 'Rdzenie'),
                items: [
                  for (final n in {1, 2, 3, 4, cores}.toList()..sort())
                    DropdownMenuItem(value: n, child: Text('$n')),
                ],
                onChanged: (v) => set(() => cores = v!),
              ),
              DropdownButtonFormField<int>(
                initialValue: memory,
                decoration: const InputDecoration(labelText: 'Pamięć'),
                items: [
                  for (final n in {
                    256,
                    512,
                    1024,
                    2048,
                    4096,
                    memory,
                  }.toList()..sort())
                    DropdownMenuItem(value: n, child: Text('$n MB')),
                ],
                onChanged: (v) => set(() => memory = v!),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Zapisz'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      await run('Zapisuję…', () => pve!.resize(cores: cores, memory: memory));
    }
  }

  @override
  Widget build(BuildContext context) => pve == null
      ? NetCard('Proxmox', _setup())
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _manage(),
        );

  Widget _errorText() =>
      Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error));

  List<Widget> _setup() => [
    const Text(
      'Start, restart i migawki kontenera z programu. Potrzebny jest kod z '
      'konsoli hosta Proxmox. Daje prawa tylko do tego jednego kontenera; '
      'hasło root nie jest potrzebne.',
    ),
    if (!widget.app.sync.secrets.available)
      const Text(
        'Magazyn haseł systemu nie działa: kod zostanie tylko do zamknięcia '
        'programu.',
      ),
    const SizedBox(height: 8),
    const Text(
      'Jak połączyć:\n'
      '1. Otwórz panel Proxmox w przeglądarce: https://ADRES_PROXMOXA:8006 '
      '(adres hosta, nie kontenera).\n'
      '2. Kliknij po lewej nazwę serwera (nie kontener), potem „Shell”.\n'
      '3. Po lewej na liście odczytaj numer kontenera z serwerem Obwodu i '
      'wpisz go niżej.\n'
      '4. Skopiuj polecenie, które się pokaże, wklej je w Shell i naciśnij '
      'Enter.\n'
      '5. Skopiuj całą linię zaczynającą się od „obwod-pve|”, wklej w pole '
      '„Wklej kod z Proxmoxa” i naciśnij „Połącz”.',
    ),
    const SizedBox(height: 8),
    TextField(
      controller: container,
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(
        labelText: 'Numer kontenera z serwerem (np. 105)',
      ),
      onChanged: (_) => setState(() {}),
    ),
    const SizedBox(height: 8),
    if (RegExp(r'^\d+$').hasMatch(container.text.trim()))
      CommandBox(tokenCommand(container.text.trim())),
    const SizedBox(height: 8),
    TextField(
      controller: code,
      obscureText: true,
      decoration: const InputDecoration(labelText: 'Wklej kod z Proxmoxa'),
    ),
    const SizedBox(height: 8),
    FilledButton(onPressed: save, child: const Text('Połącz')),
    if (error.isNotEmpty) _errorText(),
  ];

  List<Widget> _manage() {
    final s = status;
    final idle = busy.isEmpty;
    final theme = Theme.of(context);
    return [
      if (!idle) ...[Text(busy), const LinearProgressIndicator()],
      if (error.isNotEmpty) _errorText(),
      if (s == null && idle)
        OutlinedButton(
          onPressed: () => run('Łączę z Proxmoksem…', () async {}),
          child: const Text('Spróbuj jeszcze raz'),
        ),
      if (s != null) ...[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Kontener ${pve!.config.vmid} · ${s.name}',
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  '${s.running ? 'włączony' : 'zatrzymany'} · Proxmox '
                  '${Uri.parse(pve!.config.url).host}'
                  '${s.onBoot ? ' · start razem z hostem' : ''}'
                  '${s.running && s.uptime >= 3600 ? '\nwłączony od ${_long(s.uptime)}' : ''}',
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: idle && !s.running
                          ? () => run('Uruchamiam…', pve!.start)
                          : null,
                      child: const Text('Start'),
                    ),
                    OutlinedButton(
                      onPressed: idle && s.running
                          ? () => ask(
                              'Uruchomić serwer ponownie? Przez chwilę nikt '
                                  'nie zsynchronizuje.',
                              'Uruchamiam ponownie…',
                              pve!.reboot,
                            )
                          : null,
                      child: const Text('Restart'),
                    ),
                    OutlinedButton(
                      onPressed: idle && s.running
                          ? () => ask(
                              'Zatrzymać serwer? Synchronizacja nie będzie '
                                  'działać, dopóki go nie uruchomisz.',
                              'Zatrzymuję…',
                              pve!.stop,
                            )
                          : null,
                      child: const Text('Zatrzymaj'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _bar(
                  'Procesor (rdzenie: ${s.cores})',
                  '${(s.cpu * 100).round()}%',
                  s.cpu,
                ),
                _bar(
                  'Pamięć',
                  '${bytesWords(s.memory)} z ${bytesWords(s.maxMemory)}',
                  s.maxMemory == 0 ? 0 : s.memory / s.maxMemory,
                ),
                _bar(
                  'Dysk',
                  '${bytesWords(s.disk)} z ${bytesWords(s.maxDisk)}',
                  s.maxDisk == 0 ? 0 : s.disk / s.maxDisk,
                ),
                OutlinedButton(
                  onPressed: idle ? () => resize(s) : null,
                  child: const Text('Zmień przydział…'),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Migawki', style: theme.textTheme.titleMedium),
                if (snapshots.isEmpty) const Text('Nie ma jeszcze żadnej.'),
                for (final snap in snapshots) _snapshot(snap, idle),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: idle
                      ? () => run(
                          'Robię migawkę…',
                          () => pve!.snapshot(DateTime.now()),
                        )
                      : null,
                  child: const Text('Zrób migawkę'),
                ),
                const Text(
                  'Migawka to nie kopia zapasowa: leży na tym samym dysku.',
                ),
              ],
            ),
          ),
        ),
      ],
      TextButton(
        onPressed: idle
            ? () async {
                if (!await confirm(
                  context,
                  'Usunąć token z tego urządzenia?',
                )) {
                  return;
                }
                await savePve(widget.app, null);
                if (mounted) setState(connect);
              }
            : null,
        child: const Text('Usuń token z tego urządzenia'),
      ),
    ];
  }

  static String _long(int seconds) =>
      seconds >= 86400 ? '${seconds ~/ 86400} dni' : '${seconds ~/ 3600} godz.';

  Widget _bar(String label, String value, double part) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(value),
          ],
        ),
        LinearProgressIndicator(value: part.clamp(0, 1).toDouble()),
      ],
    ),
  );

  Widget _snapshot(PveSnapshot snap, bool idle) {
    final t = snap.time;
    String two(int n) => '$n'.padLeft(2, '0');
    final when = t == null
        ? ''
        : '${two(t.day)}.${two(t.month)}, ${two(t.hour)}:${two(t.minute)}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(snap.description.isEmpty ? snap.name : snap.description),
      subtitle: Text(
        [when, if (snap.description.isNotEmpty) snap.name].join(' · '),
      ),
      trailing: Wrap(
        children: [
          TextButton(
            onPressed: idle
                ? () async {
                    if (!await confirm(
                          context,
                          'Cofnąć serwer do stanu z $when? Zniknie z niego '
                          'wszystko, co przyszło później.',
                        ) ||
                        !mounted ||
                        !await confirm(
                          context,
                          'Na pewno? Urządzenia dosyłają potem tylko to, co '
                          'same mają.',
                        )) {
                      return;
                    }
                    await run('Cofam…', () => pve!.rollback(snap.name));
                  }
                : null,
            child: const Text('Cofnij'),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Usuń migawkę',
            onPressed: idle
                ? () => ask(
                    'Usunąć migawkę z $when?',
                    'Usuwam…',
                    () => pve!.deleteSnapshot(snap.name),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
