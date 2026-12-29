import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'package:obwod/core/app.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/modules/account/ui/welcome_screen.dart';
import 'package:obwod/modules/databases/ui/database_bar.dart';
import 'package:obwod/modules/databases/data/databases.dart';
import 'package:obwod/modules/server/data/local_server.dart';
import 'package:obwod/modules/server/data/server_backup.dart';
import 'package:obwod/shell/home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final databases = Databases(dir.path);
    databases.current; // błąd otwarcia ma trafić do komunikatu niżej
    runApp(ObwodRoot(databases));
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
  const ObwodRoot(this.databases, {super.key});
  final Databases databases;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: databases,
    builder: (_, _) => ObwodApp(
      databases.current,
      key: ValueKey(databases.activeId),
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
  });
  final AppData app;
  final bool checkUpdates;

  /// Przy pierwszym uruchomieniu pokaż logowanie.
  final bool welcome;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: app.look,
    builder: (_, look, _) => MaterialApp(
      title: 'Obwód',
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
        return app.databases == null ? page : DatabaseBar(app.databases!, page);
      },
      home: _Start(app, checkUpdates: checkUpdates, welcome: welcome),
    ),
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
