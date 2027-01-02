import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/data/secrets.dart';
import 'package:obwod/core/version.dart';
import 'package:obwod/modules/lock/data/app_lock.dart';
import 'package:obwod/modules/lock/ui/lock_gate.dart';
import 'package:obwod/modules/sync/data/sync.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/modules/account/ui/welcome_screen.dart';
import 'package:obwod/modules/databases/ui/database_bar.dart';
import 'package:obwod/app/databases.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/data/server_backup.dart';
import 'package:obwod/shell/home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    var dir = await getApplicationSupportDirectory();
    // Linux potrafi podsunąć stary katalog „obwod” także wersji testowej
    if (isTestChannel) dir = Directory(p.join(dir.path, 'test-dane'));
    await dir.create(recursive: true);
    Sync.deviceName = await _deviceName();
    final secrets = await Secrets.load(const SystemSecretStore());
    final databases = Databases(dir.path, secrets: secrets);
    databases.current; // błąd otwarcia ma trafić do komunikatu niżej
    runApp(ObwodRoot(databases, lock: AppLock(dir.path)));
    if (canRunServer) _runServer(localServer(databases.root));
  } catch (e) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(child: Text('Nie można otworzyć bazy: $e')),
        ),
      ),
    );
  }
}

Future<String> _deviceName() async {
  try {
    if (!Platform.isAndroid) return Platform.localHostname;
    return await const MethodChannel('obwod/przypomnienia')
            .invokeMethod<String>('device') ??
        'telefon';
  } on Exception {
    return Platform.isAndroid ? 'telefon' : 'komputer';
  }
}

/// Serwer na tym komputerze: rusza z programem i gaśnie razem z nim.
void _runServer(LocalServer server) {
  AppLifecycleListener(
    onExitRequested: () async {
      await server.stop();
      return AppExitResponse.exit;
    },
  );
  if (server.autostart && server.installed) {
    // błąd widać w oknie „Serwer na tym komputerze” po ręcznym uruchomieniu
    server.start().catchError((Object e) => debugPrint('serwer: $e'));
  }
  // codzienna kopia danych serwera, sprawdzana co godzinę
  final backups = ServerBackups(server.directory);
  var busy = false;
  Future<void> backup() async {
    if (busy || !backups.due(DateTime.now())) return;
    busy = true;
    try {
      await backups.run();
    } catch (e) {
      debugPrint('kopia serwera: $e');
    }
    busy = false;
  }

  Timer(const Duration(minutes: 1), backup);
  Timer.periodic(const Duration(hours: 1), (_) => backup());
}

/// Po przełączeniu bazy cały program buduje się od nowa na innych danych.
class ObwodRoot extends StatelessWidget {
  const ObwodRoot(this.databases, {super.key, this.lock});
  final Databases databases;
  final AppLock? lock;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: databases,
    builder: (_, _) => ObwodApp(
      databases.current,
      key: ValueKey(databases.activeId),
      appLock: lock,
      checkUpdates: databases.switches == 0,
      welcome: databases.switches == 0 && !databases.isTest,
    ),
  );
}

class ObwodApp extends StatelessWidget {
  const ObwodApp(
    this.app, {
    super.key,
    this.checkUpdates = false,
    this.welcome = false,
    this.appLock,
  });
  final AppData app;

  /// Blokada PIN; bez niej (testy) program otwiera się od razu.
  final AppLock? appLock;
  final bool checkUpdates;

  /// Przy pierwszym uruchomieniu pokaż logowanie.
  final bool welcome;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: app.look,
    builder: (_, look, _) => MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: obwodTheme(look.palette(Brightness.light), look),
      darkTheme: obwodTheme(look.palette(Brightness.dark), look),
      themeMode: look.system
          ? ThemeMode.system
          : palettes[look.theme]!.brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final page = MediaQuery(
          data: media.copyWith(
            textScaler: look.largeText
                ? TextScaler.linear(media.textScaler.scale(1) * 1.15)
                : null,
            disableAnimations: media.disableAnimations || !look.motion,
          ),
          child: child!,
        );
        final shown = app.databases == null
            ? page
            : DatabaseBar(app.databases!, page);
        final lock = appLock;
        final whole = lock == null ? shown : LockGate(app, lock, shown);
        return isTestChannel ? TestMark(whole) : whole;
      },
      home: _Start(app, checkUpdates: checkUpdates, welcome: welcome),
    ),
  );
}

/// Znak wersji testowej: mały, na środku u góry, żeby nie zasłaniał przycisków.
class TestMark extends StatelessWidget {
  const TestMark(this.child, {super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      child,
      const Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFFE8590C),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(6)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  'TEST',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _Start extends StatefulWidget {
  const _Start(this.app, {required this.checkUpdates, required this.welcome});
  final AppData app;
  final bool checkUpdates, welcome;
  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  late bool welcome =
      widget.welcome &&
      !widget.app.sync.loggedIn &&
      widget.app.settings.get('welcomed').isEmpty;

  @override
  Widget build(BuildContext context) => welcome
      ? WelcomeScreen(widget.app, onDone: () => setState(() => welcome = false))
      : Home(widget.app, checkUpdates: widget.checkUpdates);
}
