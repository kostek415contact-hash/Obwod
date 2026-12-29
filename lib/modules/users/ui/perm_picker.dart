import 'package:flutter/material.dart';

import 'package:obwod/modules/users/data/access.dart';

/// „Wyceny: edycja · Cennik: podgląd”.
String describePerms(Set<String> perms) {
  final parts = [
    for (final a in areas)
      if (levelOf(perms, a.key) != Level.none)
        '${a.label}: ${levelOf(perms, a.key).label.toLowerCase()}',
  ];
  return parts.isEmpty ? 'bez dostępu' : parts.join(' · ');
}

/// Wybór poziomu dla każdego działu i uprawnień dodatkowych.
class PermPicker extends StatelessWidget {
  const PermPicker(this.perms, {super.key, required this.onChanged, this.base});

  final Set<String> perms;
  final ValueChanged<Set<String>> onChanged;

  /// Uprawnienia grupy: działy ustawione inaczej są oznaczone.
  final Set<String>? base;

  bool _differs(String area) {
    final b = base;
    if (b == null) return false;
    Set<String> of(Set<String> s) =>
        s.where((p) => p.startsWith('$area.')).toSet();
    final mine = of(perms), group = of(b);
    return mine.length != group.length || !mine.containsAll(group);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final a in areas)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.about.isEmpty ? a.label : '${a.label} (${a.about})',
                    style: theme.textTheme.titleSmall,
                  ),
                  if (_differs(a.key))
                    Text(
                      'inaczej niż w grupie',
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final l in Level.values)
                        ChoiceChip(
                          key: ValueKey('${a.key}-${l.name}'),
                          label: Text(l.label),
                          selected: levelOf(perms, a.key) == l,
                          onSelected: (_) =>
                              onChanged(withLevel(perms, a.key, l)),
                        ),
                    ],
                  ),
                  for (final x in extras)
                    if (x.area == a.key && levelOf(perms, a.key) != Level.none)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        title: Text(x.label),
                        value: perms.contains(x.key),
                        onChanged: (v) => onChanged(
                          v == true
                              ? {...perms, x.key}
                              : ({...perms}..remove(x.key)),
                        ),
                      ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
