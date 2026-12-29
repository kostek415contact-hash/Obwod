import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/lock/data/app_lock.dart';

/// Ustawienia → Zabezpieczenia.
class LockPanel extends StatefulWidget {
  const LockPanel(
    this.app, {
    super.key,
    this.fingerprint = const Fingerprint(),
  });
  final AppData app;
  final Fingerprint fingerprint;

  @override
  State<LockPanel> createState() => _LockPanelState();
}

class _LockPanelState extends State<LockPanel> {
  late final lock = AppLock(widget.app.databases?.root ?? widget.app.directory);
  bool canFinger = false, busy = false;

  @override
  void initState() {
    super.initState();
    widget.fingerprint.available.then((yes) {
      if (mounted) setState(() => canFinger = yes);
    });
  }

  /// Okno z jednym lub dwoma polami PIN; null po anulowaniu.
  Future<List<String>?> ask(String title, List<String> labels) {
    final fields = [for (final _ in labels) TextEditingController()];
    return showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < labels.length; i++)
              TextField(
                controller: fields[i],
                autofocus: i == 0,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: digitsOnly,
                maxLength: 8,
                decoration: InputDecoration(labelText: labels[i]),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, [for (final f in fields) f.text]),
            child: const Text('Zapisz'),
          ),
        ],
      ),
    );
  }

  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Przy zmianie i wyłączaniu najpierw obecny PIN.
  Future<bool> current() async {
    if (!lock.enabled) return true;
    final given = await ask('Obecny PIN', ['PIN']);
    if (given == null) return false;
    final ok = await lock.check(given.first);
    if (!ok && mounted) say('Zły PIN.');
    return ok && mounted;
  }

  Future<void> change() async {
    if (!await current() || !mounted) return;
    final given = await ask('Nowy PIN (4–8 cyfr)', ['PIN', 'Powtórz PIN']);
    if (given == null || !mounted) return;
    if (given[0].length < 4 || given[0] != given[1]) {
      say(
        given[0].length < 4
            ? 'PIN musi mieć co najmniej 4 cyfry.'
            : 'PIN-y nie są takie same.',
      );
      return;
    }
    setState(() => busy = true);
    await lock.setPin(given[0]);
    if (mounted) {
      setState(() => busy = false);
      say('PIN zapisany. Będzie potrzebny przy otwieraniu programu.');
    }
  }

  Future<void> disable() async {
    if (!await current() || !mounted) return;
    setState(lock.disable);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        lock.enabled
            ? 'Program prosi o PIN przy otwarciu i po minucie w tle.'
            : 'Program otwiera się bez PIN-u.',
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: busy ? null : change,
        icon: const Icon(Icons.pin_outlined),
        label: Text(lock.enabled ? 'Zmień PIN' : 'Ustaw PIN'),
      ),
      if (lock.enabled) ...[
        if (canFinger)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Otwieraj odciskiem palca'),
            value: lock.fingerprint,
            onChanged: (v) => setState(() => lock.fingerprint = v),
          ),
        TextButton(onPressed: disable, child: const Text('Wyłącz blokadę')),
      ],
      const SizedBox(height: 8),
      Text(
        'Blokada działa bez sieci i nie szyfruje bazy.\n'
        '${widget.app.sync.secrets.available ? 'Klucz logowania leży w magazynie kluczy systemu.' : 'Brak magazynu kluczy w systemie: klucz logowania leży w bazie programu.'}',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}
