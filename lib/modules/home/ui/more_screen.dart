import 'package:flutter/material.dart';

import 'package:obwod/core/ui/live_view.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/motion.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/shell/modules.dart';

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
  }) => Pressable(
    child: Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(
              // ustawienia mają pola tekstowe, których nie wolno podmienić
              builder: (_) => label == 'Ustawienia'
                  ? screen(app)
                  : LiveView(app.revision, () => screen(app)),
            ),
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
          for (final m in modules)
            if (!m.phoneTab && m.shown(app))
              tile(m.label, m.icon, m.screen, badge: m.count(app)),
        ],
      ),
    ),
  );
}
