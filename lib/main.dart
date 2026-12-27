import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'core/app.dart';
import 'core/database.dart';
import 'modules/clients/clients_screen.dart';
import 'modules/pricelist/pricelist_screen.dart';
import 'modules/quotes/quotes_screen.dart';
import 'modules/settings/settings_screen.dart';
import 'modules/updates/update_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    runApp(
      ObwodApp(
        AppData(openDatabase(p.join(dir.path, 'obwod.db')), dir.path),
        checkUpdates: true,
      ),
    );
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

/// Moduły: dodanie nowego to jeden wpis na tej liście.
final modules =
    <({String label, IconData icon, Widget Function(AppData) screen})>[
      (
        label: 'Wyceny',
        icon: Icons.request_quote_outlined,
        screen: QuotesScreen.new,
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

  @override
  void initState() {
    super.initState();
    if (widget.checkUpdates && widget.app.settings.get('autoUpdate') != '0') {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => checkForUpdate(context, widget.app),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final body = KeyedSubtree(
      key: ValueKey(index),
      child: modules[index].screen(widget.app),
    );
    void select(int i) => setState(() => index = i);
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
                        icon: Icon(m.icon),
                        label: Text(m.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: select,
              destinations: [
                for (final m in modules)
                  NavigationDestination(icon: Icon(m.icon), label: m.label),
              ],
            ),
    );
  }
}
