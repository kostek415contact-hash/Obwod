import 'package:flutter/material.dart';

import '../../core/app.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';

/// Wybór motywu i wygody czytania.
class LookScreen extends StatelessWidget {
  const LookScreen(this.app, {super.key});
  final AppData app;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Wygląd')),
    body: Narrow(
      width: 560,
      child: ValueListenableBuilder(
        valueListenable: app.look,
        builder: (context, look, _) => ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in palettes.entries)
                  _Swatch(
                    e.value,
                    selected: look.theme == e.key,
                    // wybrany motyw ma być widać od razu
                    onTap: () =>
                        app.setLook(look.copyWith(theme: e.key, system: false)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('Jak w systemie'),
                    subtitle: const Text(
                      'gdy system ma ciemny tryb, włącza się ciemny motyw',
                    ),
                    value: look.system,
                    onChanged: (v) => app.setLook(look.copyWith(system: v)),
                  ),
                  SwitchListTile(
                    title: const Text('Duże przyciski'),
                    subtitle: const Text('do pracy w rękawicach'),
                    value: look.big,
                    onChanged: (v) => app.setLook(look.copyWith(big: v)),
                  ),
                  SwitchListTile(
                    title: const Text('Większy tekst'),
                    value: look.largeText,
                    onChanged: (v) => app.setLook(look.copyWith(largeText: v)),
                  ),
                  SwitchListTile(
                    title: const Text('Zwarta lista'),
                    subtitle: const Text('więcej pozycji na ekranie'),
                    value: look.compact,
                    onChanged: (v) => app.setLook(look.copyWith(compact: v)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.palette, {required this.selected, required this.onTap});
  final Palette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget dot(Color c) => Container(
      width: 28,
      height: 12,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 160,
          height: 82,
          decoration: BoxDecoration(
            color: palette.background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? palette.primary : palette.line,
              width: selected ? 4 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                palette.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.text,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [dot(palette.accent), dot(palette.primary)],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
