import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/widgets.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/ui/test_kind.dart';
import 'package:obwod/modules/protocols/ui/merge_points.dart';
import 'package:obwod/modules/protocols/ui/rcd_tree_view.dart';
import 'package:obwod/modules/protocols/data/merge.dart';

part 'measurements_toolbar.dart';
part 'measurements_selection.dart';

/// Zakładka pomiarów: drzewo różnicówek i obwodów, na dużym ekranie z panelem
/// obok.
class Measurements extends StatefulWidget {
  const Measurements(
    this.app,
    this.p, {
    required this.onQuick,
    required this.onDescribe,
    required this.change,
    required this.typed,
    required this.onSeries,
    required this.onAdd,
    required this.onDuplicate,
    required this.onRemove,
    required this.imports,
    required this.saveSet,
    required this.jump,
    this.onUndo,
    super.key,
  });
  final AppData app;
  final Protocol p;
  final VoidCallback onDescribe;
  final void Function(Test) onQuick;
  final VoidCallback saveSet;

  final VoidCallback? onUndo;

  /// Punkt, do którego trzeba przejść (wyszukiwarka, lista braków).
  final ValueNotifier<String?> jump;
  final void Function(VoidCallback) change, typed;
  final void Function(Circuit) onDuplicate, onRemove;
  final void Function(String floor, String room) onSeries, onAdd;

  /// Wczytywanie punktów: ze starego protokołu, rozdzielnicy i miernika.
  final List<(IconData, String, VoidCallback)> imports;

  @override
  State<Measurements> createState() => _MeasurementsState();
}

class _MeasurementsState extends State<Measurements> {
  /// [setState] dla części ekranu w osobnych plikach.
  void update(VoidCallback f) => setState(f);

  /// Podpowiedzi łączenia faz, z których użytkownik zrezygnował.
  final dismissed = <String>{};

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    if (p.circuits.isEmpty) return emptyState();
    return RcdTreeView(
      p,
      protocols: widget.app.protocols.peek(),
      jump: widget.jump,
      change: widget.change,
      typed: widget.typed,
      onDuplicate: widget.onDuplicate,
      onRemove: widget.onRemove,
      onUndo: widget.onUndo,
      header: (add) => [treeBar(add), suggestion()],
    );
  }

  /// Pusty protokół: trzy sposoby na początek.
  Widget emptyState() {
    final theme = Theme.of(context);
    Widget tile(IconData icon, String title, String sub, VoidCallback? on) =>
        SizedBox(
          width: 230,
          height: 116,
          child: FilledButton.tonal(
            onPressed: on,
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon),
                const SizedBox(height: 6),
                Text(title, textAlign: TextAlign.center),
                Text(
                  sub,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
    final old = widget.imports.where((i) => i.$1 == Icons.history).firstOrNull;
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Nie ma jeszcze punktów', style: theme.textTheme.titleLarge),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                tile(
                  Icons.add,
                  'Dodaj punkty',
                  'kilka naraz',
                  () => widget.onAdd('', ''),
                ),
                Builder(
                  builder: (context) => tile(
                    Icons.download_outlined,
                    'Wczytaj punkty',
                    'z miernika, pliku albo opisu',
                    () => loadAt(boxOf(context)!),
                  ),
                ),
                if (old != null)
                  tile(old.$1, old.$2, 'punkty bez wyników', old.$3),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> loadAt(Rect at) async {
    final screen = MediaQuery.sizeOf(context);
    final picked = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(
        at.left,
        at.bottom,
        screen.width - at.right,
        0,
      ),
      items: [
        PopupMenuItem(value: widget.onDescribe, child: const Text('Z opisu')),
        for (final (_, label, action) in widget.imports)
          PopupMenuItem(value: action, child: Text(label)),
      ],
    );
    picked?.call();
  }
}

/// Prostokąt przycisku, pod którym otwiera się menu.
Rect? boxOf(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
}
