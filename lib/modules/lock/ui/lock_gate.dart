import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/lock/data/app_lock.dart';
import 'package:obwod/modules/sync/data/api.dart';

/// Po takim czasie w tle program znów prosi o PIN.
const lockAfter = Duration(minutes: 1);

/// Zasłania cały program (razem z otwartymi oknami), dopóki nie padnie PIN.
/// Ekrany pod spodem zostają, więc niczego się nie traci.
class LockGate extends StatefulWidget {
  const LockGate(
    this.app,
    this.lock,
    this.child, {
    super.key,
    this.fingerprint = const Fingerprint(),
    this.clock = DateTime.now,
    this.desktop,
  });
  final AppData app;
  final AppLock lock;
  final Widget child;
  final Fingerprint fingerprint;
  final DateTime Function() clock;

  /// Na komputerze „w tle” to także okno bez fokusu. Null: wg systemu.
  final bool? desktop;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  late bool locked = widget.lock.enabled;
  DateTime? _hidden;
  Timer? _away;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _away?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _lock() {
    if (!mounted || locked || !widget.lock.enabled) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => locked = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final desktop = widget.desktop ?? !(Platform.isAndroid || Platform.isIOS);
    // na telefonie „inactive” to np. pytanie o uprawnienia, nie wyjście
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        (desktop && state == AppLifecycleState.inactive)) {
      _hidden ??= widget.clock();
      if (desktop) _away ??= Timer(lockAfter, _lock);
    } else if (state == AppLifecycleState.resumed) {
      final since = _hidden;
      _hidden = null;
      _away?.cancel();
      _away = null;
      if (since != null && widget.clock().difference(since) >= lockAfter) {
        _lock();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeFocus(
        excluding: locked,
        child: Offstage(offstage: locked, child: widget.child),
      ),
      if (locked)
        // własny Navigator: okno jest nad nawigatorem programu
        HeroControllerScope.none(
          child: Navigator(
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => LockScreen(
                widget.app,
                widget.lock,
                fingerprint: widget.fingerprint,
                onUnlock: () => setState(() => locked = false),
              ),
            ),
          ),
        ),
    ],
  );
}

class LockScreen extends StatefulWidget {
  const LockScreen(
    this.app,
    this.lock, {
    super.key,
    required this.onUnlock,
    required this.fingerprint,
  });
  final AppData app;
  final AppLock lock;
  final VoidCallback onUnlock;
  final Fingerprint fingerprint;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String pin = '', error = '';
  bool busy = false, canFinger = false;

  @override
  void initState() {
    super.initState();
    if (widget.lock.fingerprint) {
      widget.fingerprint.available.then((yes) {
        if (!mounted || !yes) return;
        setState(() => canFinger = true);
        finger();
      });
    }
  }

  Future<void> finger() async {
    if (await widget.fingerprint.ask() && mounted) {
      widget.lock.passed();
      widget.onUnlock();
    }
  }

  void type(String digit) {
    if (busy || pin.length >= 8) return;
    setState(() {
      pin += digit;
      error = '';
    });
  }

  void erase() {
    if (busy || pin.isEmpty) return;
    setState(() => pin = pin.substring(0, pin.length - 1));
  }

  Future<void> open() async {
    if (busy || pin.length < 4) return;
    setState(() => busy = true);
    final ok = await widget.lock.check(pin);
    if (!mounted) return;
    if (ok) {
      widget.onUnlock();
      return;
    }
    final wait = widget.lock.wait;
    setState(() {
      busy = false;
      pin = '';
      error = wait > Duration.zero
          ? 'Za dużo prób. Odczekaj ${wait.inSeconds + 1} s.'
          : 'Zły PIN.';
    });
  }

  KeyEventResult key(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final c = event.character;
    if (c != null && RegExp(r'^\d$').hasMatch(c)) {
      type(c);
    } else if (event.logicalKey == LogicalKeyboardKey.backspace) {
      erase();
    } else if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      open();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Bez PIN-u można wejść tylko znając hasło do serwera (potrzebna sieć).
  Future<void> forgot() async {
    final sync = widget.app.sync;
    final password = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nie pamiętam PIN-u'),
        content: sync.server.isEmpty || sync.email.isEmpty
            ? const Text(
                'Ta baza nie jest połączona z serwerem, więc PIN-u nie da się '
                'zdjąć bez utraty danych. Spróbuj sobie przypomnieć.',
              )
            : TextField(
                controller: password,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Hasło do serwera (${sync.email})',
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Anuluj'),
          ),
          if (sync.server.isNotEmpty && sync.email.isNotEmpty)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Zdejmij PIN'),
            ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      await sync.login(sync.server, sync.email, password.text);
      widget.lock.disable();
      if (mounted) widget.onUnlock();
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is ApiException && e.status == 400
              ? 'Złe hasło.'
              : describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget button(Widget child, VoidCallback? onTap) => SizedBox(
      width: 76,
      height: 60,
      child: FilledButton.tonal(
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          textStyle: const TextStyle(fontSize: 22),
        ),
        onPressed: onTap,
        child: child,
      ),
    );
    Widget digit(String d) => button(Text(d), () => type(d));
    final rows = [
      [digit('1'), digit('2'), digit('3')],
      [digit('4'), digit('5'), digit('6')],
      [digit('7'), digit('8'), digit('9')],
      [
        button(const Icon(Icons.backspace_outlined), erase),
        digit('0'),
        button(const Icon(Icons.check), busy ? null : open),
      ],
    ];
    return Scaffold(
      body: Focus(
        autofocus: true,
        onKeyEvent: key,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 40),
                const SizedBox(height: 8),
                Text(
                  'Podaj PIN',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  pin.isEmpty ? ' ' : '●' * pin.length,
                  style: const TextStyle(fontSize: 26, letterSpacing: 6),
                ),
                Text(
                  error.isEmpty ? ' ' : error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 8),
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: row,
                    ),
                  ),
                const SizedBox(height: 8),
                if (canFinger)
                  OutlinedButton.icon(
                    onPressed: finger,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Odcisk palca'),
                  ),
                TextButton(
                  onPressed: busy ? null : forgot,
                  child: const Text('Nie pamiętam PIN-u'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
