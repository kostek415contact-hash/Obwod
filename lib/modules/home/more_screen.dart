import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/ui.dart';
import '../jobs/jobs_screen.dart';
import '../pricelist/pricelist_screen.dart';
import '../protocols/protocols_screen.dart';
import '../protocols/reminders.dart';
import '../settings/look_screen.dart';
import '../settings/settings_screen.dart';
import '../stock/stock_screen.dart';
import '../sync/sync_screen.dart';
import '../users/users_screen.dart';

/// Pozostałe moduły na telefonie.
class MoreScreen extends StatefulWidget {
  const MoreScreen(this.app, {super.key});
  final AppData app;
  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  AppData get app => widget.app;

  Widget tile(
    String label,
    IconData icon,
    Widget Function(AppData) screen, {
    int badge = 0,
  }) => Card(
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => screen(app)),
        );
        if (mounted) setState(() {});
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Badge(
            isLabelVisible: badge > 0,
            label: Text('$badge'),
            child: Icon(icon, size: 28),
          ),
          const SizedBox(height: 8),
          Text(label, textAlign: TextAlign.center),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Więcej')),
    body: Narrow(
      width: 560,
      child: GridView.extent(
        padding: const EdgeInsets.all(12),
        maxCrossAxisExtent: 200,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: 1.5,
        children: [
          tile('Zlecenia', Icons.event_outlined, JobsScreen.new),
          tile(
            'Protokoły',
            Icons.fact_check_outlined,
            ProtocolsScreen.new,
            badge: reminders(app.protocols.all()).length,
          ),
          tile('Cennik', Icons.list_alt, PriceListScreen.new),
          tile('Magazyn', Icons.warehouse_outlined, StockScreen.new),
          tile('Synchronizacja', Icons.sync, SyncScreen.new),
          if (managesUsers(app))
            tile('Pracownicy', Icons.badge_outlined, UsersScreen.new),
          tile('Wygląd', Icons.palette_outlined, LookScreen.new),
          tile('Ustawienia', Icons.settings_outlined, SettingsScreen.new),
        ],
      ),
    ),
  );
}
