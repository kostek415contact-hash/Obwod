import 'package:flutter/material.dart';

import 'package:obwod/core/util/input.dart';
import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/modules/settings/data/settings.dart';

/// Dane firmy; zapisują się od razu podczas pisania.
class CompanyForm extends StatefulWidget {
  const CompanyForm(this.app, {super.key});
  final AppData app;
  @override
  State<CompanyForm> createState() => _CompanyFormState();
}

class _CompanyFormState extends State<CompanyForm> {
  bool saved = false;

  String? problem(String key, String value) {
    if (value.isEmpty) return null;
    if (key == 'nip' && value.replaceAll(RegExp(r'[\s-]'), '').length != 10) {
      return 'NIP ma 10 cyfr';
    }
    if (key == 'email' && !RegExp(r'^\S+@\S+\.\S+$').hasMatch(value)) {
      return 'To nie wygląda na adres e-mail';
    }
    return null;
  }

  Widget field(String key) {
    final value = widget.app.settings.get(key);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        initialValue: value,
        keyboardType: switch (key) {
          'phone' => TextInputType.phone,
          'nip' => TextInputType.number,
          'email' => TextInputType.emailAddress,
          _ => null,
        },
        textCapitalization: switch (key) {
          'company' || 'address' => TextCapitalization.words,
          'footer' => TextCapitalization.sentences,
          _ => TextCapitalization.none,
        },
        autocorrect: key != 'email',
        inputFormatters: switch (key) {
          'phone' => phoneInput,
          'nip' => nipInput,
          _ => null,
        },
        decoration: InputDecoration(
          labelText: SettingsRepo.fields[key],
          errorText: problem(key, value),
        ),
        onChanged: (v) => setState(() {
          widget.app.settings.set(key, v.trim());
          saved = true;
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          saved ? 'Zapisano ✓' : 'Te dane trafiają na PDF.',
          style: TextStyle(color: Palette.of(context).muted),
        ),
      ),
      field('company'),
      field('address'),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: field('nip')),
          const SizedBox(width: 8),
          Expanded(child: field('phone')),
        ],
      ),
      field('email'),
      field('footer'),
      field('bank'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(SettingsRepo.fields['vat_exempt']!),
        subtitle: const Text('Nowe wyceny dostają „zw.” zamiast stawki'),
        value: widget.app.settings.get('vat_exempt') == '1',
        onChanged: (v) => setState(() {
          widget.app.settings.set('vat_exempt', v ? '1' : '');
          saved = true;
        }),
      ),
      if (widget.app.settings.get('vat_exempt') == '1') field('vat_basis'),
    ],
  );
}
