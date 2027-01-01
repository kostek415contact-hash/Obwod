import 'package:flutter/material.dart';

import 'package:obwod/core/ui/live_view.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/modules/server/ui/manage_server_screen.dart';
import 'package:obwod/modules/server/ui/new_server_screen.dart';
import 'package:obwod/modules/server/ui/versions_screen.dart';
import 'package:obwod/modules/sync/ui/sync_screen.dart';

enum NetTab { sync, server, proxmox, fresh, versions }

/// Token i prośby do serwera dają nad nim władzę: tylko właściciel.
bool managesServer(AppData app) =>
    !app.sync.loggedIn || app.sync.role == 'owner';

Widget _screen(AppData app, NetTab tab) => switch (tab) {
  NetTab.sync => SyncScreen(app),
  NetTab.server => ManageServerScreen(app),
  NetTab.proxmox => ManageServerScreen(app, proxmox: true),
  NetTab.fresh => NewServerScreen(app),
  NetTab.versions => VersionsScreen(app),
};

/// Wspólna góra czterech ekranów synchronizacji i serwera. Na komputerze
/// serwer i Proxmox są na jednym ekranie, na telefonie osobno.
class NetFrame extends StatelessWidget {
  const NetFrame(
    this.app, {
    required this.tab,
    required this.title,
    required this.body,
    super.key,
  });
  final AppData app;
  final NetTab tab;
  final String title;
  final Widget body;

  Widget _tab(
    BuildContext context,
    NetTab t,
    String label, {
    required bool active,
  }) {
    final style = isWide(context)
        ? null
        : const ButtonStyle(
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 4),
            ),
            minimumSize: WidgetStatePropertyAll(Size(0, 44)),
          );
    final text = FittedBox(fit: BoxFit.scaleDown, child: Text(label));
    if (active) {
      return FilledButton(style: style, onPressed: () {}, child: text);
    }
    return OutlinedButton(
      style: style,
      // bez animacji i bez odkładania na stos: to zakładki
      onPressed: () => Navigator.pushReplacement(
        context,
        PageRouteBuilder<void>(
          pageBuilder: (_, _, _) =>
              LiveView(app.revision, () => _screen(app, t)),
        ),
      ),
      child: text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final owner = managesServer(app);
    final tabs = <(NetTab, String)>[
      (NetTab.sync, wide ? 'Synchronizacja' : 'Dane'),
      if (owner) (NetTab.server, wide ? 'Serwer i Proxmox' : 'Serwer'),
      if (owner && !wide) (NetTab.proxmox, 'Proxmox'),
      if (wide) (NetTab.fresh, 'Nowy serwer'),
      (NetTab.versions, wide ? 'Wersje i kopie' : 'Wersje'),
    ];
    final active = wide && tab == NetTab.proxmox ? NetTab.server : tab;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                for (final (t, label) in tabs)
                  // na telefonie wszystkie zakładki mieszczą się na szerokość
                  Flexible(
                    flex: wide ? 0 : 1,
                    fit: wide ? FlexFit.loose : FlexFit.tight,
                    child: Padding(
                      padding: EdgeInsets.only(right: wide ? 8 : 4),
                      child: _tab(context, t, label, active: t == active),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// Karta z tytułem, jak na makietach.
class NetCard extends StatelessWidget {
  const NetCard(this.title, this.children, {this.color, super.key});
  final String title;
  final List<Widget> children;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
    color: color,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          if (title.isNotEmpty) ...[
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
          ...children,
        ],
      ),
    ),
  );
}

/// „Nazwa ........ wartość”.
class NetRow extends StatelessWidget {
  const NetRow(this.label, this.value, {super.key});
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    // etykieta z lewej, wartość z prawej; długie przechodzą do nowej linii
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [Text(label), Text(value)],
      ),
    ),
  );
}

/// Kolumny na komputerze, jedna lista na telefonie.
Widget netColumns(BuildContext context, List<List<Widget>> columns) {
  final width = MediaQuery.sizeOf(context).width;
  final parts = columns.where((c) => c.isNotEmpty).toList();
  if (!isWide(context) || parts.length < 2) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [for (final c in parts) ...c],
    );
  }
  // trzy kolumny dopiero, gdy każda ma dość miejsca
  if (parts.length > 2 && width < 1150) {
    return Columns([
      parts.first,
      [for (final c in parts.skip(1)) ...c],
    ]);
  }
  return Columns(parts);
}
