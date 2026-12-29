import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/core/ui/basics.dart';

/// Wybór motywu i wygody czytania.
class LookScreen extends StatelessWidget {
  const LookScreen(this.app, {super.key});
  final AppData app;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Wygląd')),
    body: Narrow(
      width: 560,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [LookPanel(app)],
      ),
    ),
  );
}

class LookPanel extends StatelessWidget {
  const LookPanel(this.app, {super.key});
  final AppData app;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: app.look,
    builder: (context, look, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
        const SizedBox(height: 8),
        for (final (title, value, change) in [
          ('Jak w systemie', look.system, (bool v) => look.copyWith(system: v)),
          ('Duże przyciski', look.big, (bool v) => look.copyWith(big: v)),
          (
            'Większy tekst',
            look.largeText,
            (bool v) => look.copyWith(largeText: v),
          ),
          ('Zwarta lista', look.compact, (bool v) => look.copyWith(compact: v)),
          ('Animacje', look.motion, (bool v) => look.copyWith(motion: v)),
        ])
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(title),
            value: value,
            onChanged: (v) => app.setLook(change(v)),
          ),
      ],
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
          width: 150,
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
