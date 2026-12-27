import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'core/app.dart';
import 'core/widgets.dart';
import 'modules/clients/clients_screen.dart';
import 'modules/databases/database_bar.dart';
import 'modules/databases/databases.dart';
import 'modules/jobs/jobs_screen.dart';
import 'modules/pricelist/pricelist_screen.dart';
import 'modules/protocols/protocols_screen.dart';
import 'modules/protocols/reminders.dart';
import 'modules/quotes/quotes_screen.dart';
import 'modules/settings/settings_screen.dart';
import 'modules/shopping/shopping_screen.dart';
import 'modules/stock/restock.dart';
import 'modules/sync/auto_sync.dart';
import 'modules/sync/sync_bar.dart';
import 'modules/updates/update_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final databases = Databases(dir.path);
    databases.current; // błąd otwarcia ma trafić do komunikatu niżej
    runApp(ObwodRoot(databases));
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
    ),
  );
}

/// Moduły: dodanie nowego to jeden wpis na tej liście.
final modules =
    <({String label, IconData icon, Widget Function(AppData) screen})>[
      (label: 'Zlecenia', icon: Icons.event_outlined, screen: JobsScreen.new),
      (
        label: 'Wyceny',
        icon: Icons.request_quote_outlined,
        screen: QuotesScreen.new,
      ),
      (
        label: 'Protokoły',
        icon: Icons.fact_check_outlined,
        screen: ProtocolsScreen.new,
      ),
      (
        label: 'Zakupy',
        icon: Icons.shopping_cart_outlined,
        screen: ShoppingScreen.new,
      ),
      (label: 'Klienci', icon: Icons.people_outline, screen: ClientsScreen.new),
      (label: 'Cennik', icon: Icons.list_alt, screen: PriceListScreen.new),
      (
        label: 'Ustawienia',
        icon: Icons.settings_outlined,
        screen: SettingsScreen.new,
      ),
    ];

ThemeData obwodTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF1F5AA6),
    brightness: brightness,
  );
  final dark = brightness == Brightness.dark;
  return ThemeData(
    colorScheme: dark
        ? scheme
        : scheme.copyWith(primary: const Color(0xFF1F5AA6)),
    scaffoldBackgroundColor: dark
        ? const Color(0xFF121416)
        : const Color(0xFFF3F4F2),
    fontFamily: 'DejaVu',
    // sześć zakładek musi się zmieścić na wąskim telefonie
    navigationBarTheme: const NavigationBarThemeData(
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 9.5, fontFamily: 'DejaVu'),
      ),
    ),
  );
}

class ObwodApp extends StatelessWidget {
  const ObwodApp(this.app, {super.key, this.checkUpdates = false});
  final AppData app;
  final bool checkUpdates;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: app.theme,
    builder: (_, mode, _) => MaterialApp(
      title: 'Obwód',
      debugShowCheckedModeBanner: false,
      theme: obwodTheme(Brightness.light),
      darkTheme: obwodTheme(Brightness.dark),
      themeMode: mode,
      builder: app.databases == null
          ? null
          : (_, child) => DatabaseBar(app.databases!, child!),
      home: Home(app, checkUpdates: checkUpdates),
    ),
  );
}

class Home extends StatefulWidget {
  const Home(this.app, {super.key, this.checkUpdates = false});
  final AppData app;
  final bool checkUpdates;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int index = 0;
  AutoSync? auto;
  AppLifecycleListener? lifecycle;

  /// Otwarta wycena lub okno dialogowe trzymają kopię danych, której nie
  /// wolno podmienić.
  bool idle() => mounted && (ModalRoute.of(context)?.isCurrent ?? false);

  @override
  void dispose() {
    auto?.stop();
    lifecycle?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final sync = auto = AutoSync(widget.app, idle: idle)..start();
    WidgetsBinding.instance.addPostFrameCallback((_) => sync.now());
    lifecycle = AppLifecycleListener(onResume: sync.now, onHide: sync.flush);
    // po włączeniu bazy testowej i przy starcie na niej
    if (widget.app.databases case final databases? when databases.isTest) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showMessage(
          context,
          'Pracujesz na bazie testowej',
          'Włączona jest baza „${databases.active.name}”. To, co tu wpiszesz, '
              'nie trafi do głównej. Nie wysyłaj klientom dokumentów z tej bazy.',
        );
      });
    }
    if (widget.checkUpdates && widget.app.settings.get('autoUpdate') != '0') {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => checkForUpdate(context, widget.app),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    // na telefonie ustawienia otwiera się z ekranu zleceń
    final tabs = wide ? modules : modules.sublist(0, modules.length - 1);
    if (index >= tabs.length) index = 0;
    // ustawienia mają pola tekstowe: nowe dane wymagają ich odtworzenia
    final body = ValueListenableBuilder(
      valueListenable: widget.app.revision,
      builder: (_, revision, _) => KeyedSubtree(
        key: ValueKey((index, revision)),
        child: modules[index].screen(widget.app),
      ),
    );
    void select(int i) => setState(() => index = i);
    final due = reminders(widget.app.protocols.all()).length;
    final missing = shortages(widget.app).length;
    Widget icon(
      ({String label, IconData icon, Widget Function(AppData) screen}) m,
    ) {
      final count = switch (m.label) {
        'Protokoły' => due,
        'Zakupy' => missing,
        _ => 0,
      };
      return count > 0
          ? Badge(label: Text('$count'), child: Icon(m.icon))
          : Icon(m.icon);
    }

    return Scaffold(
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: index,
                  onDestinationSelected: select,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final m in modules)
                      NavigationRailDestination(
                        icon: icon(m),
                        label: Text(m.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(child: body),
                      SyncBar(widget.app),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              children: [
                Expanded(child: body),
                SyncBar(widget.app),
              ],
            ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: select,
              destinations: [
                for (final m in tabs)
                  NavigationDestination(icon: icon(m), label: m.label),
              ],
            ),
    );
  }
}
