import 'package:flutter/material.dart';

import 'package:obwod/core/ui/live_view.dart';
import 'package:obwod/core/version.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/protocols/data/notify.dart';
import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/account/ui/account.dart';
import 'package:obwod/modules/sync/data/auto_sync.dart';
import 'package:obwod/modules/sync/ui/sync_bar.dart';
import 'package:obwod/modules/updates/ui/update_dialog.dart';
import 'package:obwod/shell/modules.dart';

/// Rama programu: menu, wybrany moduł i synchronizacja w tle.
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
  bool idle() =>
      mounted &&
      ((ModalRoute.of(context)?.isCurrent ?? false) || LiveView.onTop);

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      sync.now();
      scheduleReminders(widget.app);
    });
    lifecycle = AppLifecycleListener(
      onResume: sync.resume,
      onHide: () {
        sync.flush();
        // po zmianach w protokołach terminy mogły się przesunąć
        scheduleReminders(widget.app);
      },
    );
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
    if (isTestChannel && widget.app.settings.get('testWarned').isEmpty) {
      widget.app.settings.set('testWarned', '1');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showMessage(
          context,
          'To jest wersja testowa',
          'Ma własne dane, osobne od głównego Obwodu. Nie łącz jej z główną '
              'bazą na serwerze, tylko z testową.',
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
    List<AppModule> items,
    int selected,
    ValueChanged<int> select,
    Widget Function(AppModule) icon,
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
              if (m.shown(widget.app)) m,
          ]
        : phoneTabs(widget.app);
    if (index >= tabs.length) index = 0;
    // ustawienia mają pola tekstowe: nowe dane wymagają ich odtworzenia
    final body = Appear(
      // zmiana zakładki pojawia się płynnie, odświeżenie danych bez mrugania
      key: ValueKey(tabs[index].label),
      child: ValueListenableBuilder(
        valueListenable: widget.app.revision,
        builder: (_, revision, _) => KeyedSubtree(
          key: ValueKey((tabs[index].label, revision)),
          child: tabs[index].screen(widget.app),
        ),
      ),
    );
    void select(int i) => setState(() => index = i);
    Widget icon(AppModule m) {
      final count = m.count(widget.app);
      return count > 0
          ? Badge(label: Text('$count'), child: Icon(m.icon))
          : Icon(m.icon);
    }

    final content = Column(
      children: [
        Expanded(child: body),
        AnimatedSize(
          duration: motionOff(context) ? Duration.zero : quick,
          alignment: Alignment.bottomCenter,
          child: SyncBar(widget.app),
        ),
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
