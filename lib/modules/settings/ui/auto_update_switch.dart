import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';

class AutoUpdateSwitch extends StatefulWidget {
  const AutoUpdateSwitch(this.app);
  final AppData app;
  @override
  State<AutoUpdateSwitch> createState() => _AutoUpdateSwitchState();
}

class _AutoUpdateSwitchState extends State<AutoUpdateSwitch> {
  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Sprawdzaj aktualizacje przy starcie'),
    value: widget.app.settings.get('autoUpdate') != '0',
    onChanged: (v) =>
        setState(() => widget.app.settings.set('autoUpdate', v ? '1' : '0')),
  );
}
