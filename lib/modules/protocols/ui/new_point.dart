import 'package:flutter/material.dart';

import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/data/quick_add.dart';
import 'package:obwod/modules/protocols/ui/point_panel.dart';

/// Dopisywanie punktu w miejscu: nazwa i Enter. Punkt dostaje zabezpieczenie
/// i RCD poprzedniego.
class NewPointField extends StatelessWidget {
  const NewPointField({
    required this.p,
    required this.level,
    required this.room,
    required this.name,
    required this.focus,
    required this.onAdd,
    this.wide = true,
    super.key,
  });
  final Protocol p;
  final String level, room;
  final TextEditingController name;
  final FocusNode focus;
  final void Function(Circuit) onAdd;
  final bool wide;

  void submit() {
    final c = nextPoint(p.circuits, level: level, room: room, name: name.text);
    if (c.name.isNotEmpty) {
      name.clear();
      onAdd(c);
    }
    // kursor zostaje, żeby pisać dalej
    WidgetsBinding.instance.addPostFrameCallback((_) => focus.requestFocus());
  }

  @override
  Widget build(BuildContext context) {
    final like = nextPoint(p.circuits, level: level, room: room);
    final field = TextField(
      controller: name,
      focusNode: focus,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        isDense: true,
        hintText: wide
            ? '+ nowy punkt: wpisz nazwę i naciśnij Enter'
            : '+ nowy punkt, np. Lampa',
        border: const OutlineInputBorder(),
      ),
      onSubmitted: (_) => submit(),
    );
    final gets = Text(
      'dostanie: ${breakerLabel(like)} · RCD ${rcdLabel(like)}',
      style: Theme.of(context).textTheme.bodySmall,
    );
    if (wide) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(60, 6, 8, 6),
        child: Row(
          children: [
            SizedBox(width: 430, child: field),
            const SizedBox(width: 12),
            gets,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: 8),
              FilledButton(onPressed: submit, child: const Text('Dodaj')),
            ],
          ),
          const SizedBox(height: 4),
          gets,
        ],
      ),
    );
  }
}
