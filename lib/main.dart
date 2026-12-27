import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'core/app.dart';
import 'core/theme.dart';
import 'modules/account/account.dart';
import 'modules/account/welcome_screen.dart';
import 'modules/home/more_screen.dart';
import 'modules/home/today_screen.dart';
import 'modules/stock/stock_screen.dart';
import 'modules/users/users_screen.dart';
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
      welcome: databases.switches == 0 && !databases.isTest,
    ),
  );
}

typedef Module = ({
  String label,
  IconData icon,
  Widget Function(AppData) screen,
});

/// Moduły: dodanie nowego to jeden wpis na tej liście (menu na komputerze).
/// Na telefonie cztery są na dolnym pasku, reszta w „Więcej”.
final modules = <Module>[
  (label: 'Dziś', icon: Icons.today_outlined, screen: TodayScreen.new),
  (label: 'Zlecenia', icon: Icons.event_outlined, screen: JobsScreen.new),
  (
    label: 'Wyceny',
    icon: Icons.request_quote_outlined,
    screen: QuotesScreen.new,
  ),
  (label: 'Klienci', icon: Icons.people_outline, screen: ClientsScreen.new),
  (
    label: 'Protokoły',
    icon: Icons.fact_check_outlined,
    screen: ProtocolsScreen.new,
  ),
  (label: 'Cennik', icon: Icons.list_alt, screen: PriceListScreen.new),
  (
    label: 'Zakupy',
    icon: Icons.shopping_cart_outlined,
    screen: ShoppingScreen.new,
  ),
  (label: 'Magazyn', icon: Icons.warehouse_outlined, screen: StockScreen.new),
  (label: 'Pracownicy', icon: Icons.badge_outlined, screen: UsersScreen.new),
  (
    label: 'Ustawienia',
    icon: Icons.settings_outlined,
    screen: SettingsScreen.new,
  ),
];

Module _module(String label) => modules.firstWhere((m) => m.label == label);

List<Module> _phoneTabs() => [
  for (final l in ['Dziś', 'Wyceny', 'Klienci', 'Zakupy']) _module(l),
  (label: 'Więcej', icon: Icons.menu, screen: MoreScreen.new),
];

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
        var page = child!;
        if (look.largeText) {
          final media = MediaQuery.of(context);
          page = MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(media.textScaler.scale(1) * 1.15),
            ),
            child: page,
          );
        }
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

  /// Menu boczne na komputerze i tablecie.
  Widget sideMenu(
    List<Module> items,
    int selected,
    ValueChanged<int> select,
    Widget Function(Module) icon,
  ) {
    final p = Palette.of(context);
    return Material(
      color: p.card,
      child: SizedBox(
        width: 200,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(8),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: Text(
                      'Obwód',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  for (final (i, m) in items.indexed)
                    ListTile(
                      selected: i == selected,
                      selectedTileColor: p.primary,
                      selectedColor: p.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      leading: icon(m),
                      title: Text(m.label),
                      onTap: () => select(i),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AccountTile('Konto', accountLabel(widget.app), () async {
                    await openSync(context, widget.app);
                    if (mounted) setState(() {});
                  }),
                  if (widget.app.databases case final databases?) ...[
                    const SizedBox(height: 6),
                    AccountTile('Baza', databases.active.name, () async {
                      await openDatabases(context, widget.app);
                      if (mounted) setState(() {});
                    }),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final tabs = wide
        ? [
            for (final m in modules)
              if (m.label != 'Pracownicy' || managesUsers(widget.app)) m,
          ]
        : _phoneTabs();
    if (index >= tabs.length) index = 0;
    // ustawienia mają pola tekstowe: nowe dane wymagają ich odtworzenia
    final body = ValueListenableBuilder(
      valueListenable: widget.app.revision,
      builder: (_, revision, _) => KeyedSubtree(
        key: ValueKey((tabs[index].label, revision)),
        child: tabs[index].screen(widget.app),
      ),
    );
    void select(int i) => setState(() => index = i);
    final due = reminders(widget.app.protocols.all()).length;
    final missing = shortages(widget.app).length;
    Widget icon(Module m) {
      final count = switch (m.label) {
        'Protokoły' => due,
        'Zakupy' => missing,
        'Więcej' => due,
        _ => 0,
      };
      return count > 0
          ? Badge(label: Text('$count'), child: Icon(m.icon))
          : Icon(m.icon);
    }

    final content = Column(
      children: [
        Expanded(child: body),
        SyncBar(widget.app),
      ],
    );
    return Scaffold(
      body: wide
          ? Row(
              children: [
                sideMenu(tabs, index, select, icon),
                const VerticalDivider(width: 1),
                Expanded(child: content),
              ],
            )
          : content,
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
