import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/sheets.dart';
import 'package:obwod/core/util/input.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/clients/ui/contact.dart';

/// Czym zamknięto okno klienta (null to anulowanie).
enum ClientSaved { done, open }

/// Okno z zapisem od razu do bazy. Zwraca null po anulowaniu.
Future<Client?> editClient(BuildContext context, AppData app, Client c) async {
  if (await showClientDialog(context, c) == null) return null;
  app.clients.save(c);
  return c;
}

/// Po zatwierdzeniu wpisuje wartości do [c]; zapis należy do wywołującego.
Future<ClientSaved?> showClientDialog(
  BuildContext context,
  Client c, {
  bool offerOpen = false,
}) => showSheet<ClientSaved>(
  context,
  (_) => _ClientDialog(c, offerOpen),
  width: 680,
);

class _ClientDialog extends StatefulWidget {
  const _ClientDialog(this.client, this.offerOpen);
  final Client client;
  final bool offerOpen;
  @override
  State<_ClientDialog> createState() => _ClientDialogState();
}

class _ClientDialogState extends State<_ClientDialog> {
  late final client = widget.client;
  // „Nowy” także wtedy, gdy nazwę podpowiedziała wyszukiwarka
  late final isNew = client.phone.isEmpty && client.fullAddress.isEmpty;
  late bool company = client.company;
  late final name = TextEditingController(text: client.name);
  late final phone = TextEditingController(text: client.phone);
  late final email = TextEditingController(text: client.email);
  late final street = TextEditingController(text: client.address);
  late final zip = TextEditingController(text: client.zip);
  late final city = TextEditingController(text: client.city);
  late final notes = TextEditingController(text: client.notes);
  late final nip = TextEditingController(text: client.nip);
  String? error;

  List<TextEditingController> get all => [
    name,
    phone,
    email,
    street,
    zip,
    city,
    notes,
    nip,
  ];

  @override
  void dispose() {
    for (final c in all) {
      c.dispose();
    }
    super.dispose();
  }

  void submit(ClientSaved result) {
    final e = all.every((c) => c.text.trim().isEmpty)
        ? 'Wpisz cokolwiek, żeby było co zapisać.'
        : phoneError(phone.text.trim());
    if (e != null) {
      setState(() => error = e);
      return;
    }
    client
      ..company = company
      ..name = name.text.trim()
      ..phone = phone.text.trim()
      ..email = email.text.trim()
      ..address = street.text.trim()
      ..zip = zip.text.trim()
      ..city = city.text.trim()
      ..notes = notes.text.trim()
      ..nip = nip.text.trim();
    Navigator.pop(context, result);
  }

  Widget field(
    String label,
    TextEditingController c, {
    TextInputType? keyboard,
    bool words = false,
    List<TextInputFormatter>? formatters,
    bool autofocus = false,
    int lines = 1,
  }) => TextField(
    controller: c,
    autofocus: autofocus,
    keyboardType: keyboard,
    textCapitalization: words
        ? TextCapitalization.words
        : lines > 1
        ? TextCapitalization.sentences
        : TextCapitalization.none,
    autocorrect: keyboard != TextInputType.emailAddress,
    inputFormatters: formatters,
    minLines: 1,
    maxLines: lines,
    onSubmitted: (_) => submit(ClientSaved.done),
    decoration: InputDecoration(labelText: label),
  );

  /// Dwa pola obok siebie, a na wąskim ekranie jedno pod drugim.
  Widget pair(Widget a, Widget b, {int first = 1, int second = 1}) =>
      LayoutBuilder(
        builder: (_, box) => box.maxWidth < 420
            ? Column(children: [a, const SizedBox(height: 12), b])
            : Row(
                children: [
                  Expanded(flex: first, child: a),
                  const SizedBox(width: 12),
                  Expanded(flex: second, child: b),
                ],
              ),
      );

  Widget actions() {
    final cancel = OutlinedButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Anuluj'),
    );
    final open = OutlinedButton(
      onPressed: () => submit(ClientSaved.open),
      child: const Text('Zapisz i otwórz kartę'),
    );
    final save = mainButton(context, 'Zapisz', () => submit(ClientSaved.done));
    return LayoutBuilder(
      builder: (_, box) {
        final narrow = box.maxWidth < 500;
        final row = Row(
          children: [
            Expanded(child: cancel),
            if (widget.offerOpen && !narrow) ...[
              const SizedBox(width: 8),
              Expanded(flex: 2, child: open),
            ],
            const SizedBox(width: 8),
            Expanded(flex: 2, child: save),
          ],
        );
        if (!widget.offerOpen || !narrow) return row;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [open, const SizedBox(height: 8), row],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return SheetFrame(
      title: isNew ? 'Nowy klient' : 'Klient',
      footer: actions(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final (value, label) in [(false, 'Osoba'), (true, 'Firma')])
                ChoiceChip(
                  label: Text(label),
                  selected: company == value,
                  onSelected: (_) => setState(() => company = value),
                ),
            ],
          ),
          gap,
          field(
            company ? 'Nazwa firmy' : 'Imię i nazwisko',
            name,
            words: true,
            autofocus: isNew,
          ),
          if (company) ...[
            gap,
            field(
              'NIP',
              nip,
              keyboard: TextInputType.number,
              formatters: nipInput,
            ),
          ],
          gap,
          pair(
            field(
              'Telefon',
              phone,
              keyboard: TextInputType.phone,
              formatters: phoneInput,
            ),
            field('E-mail', email, keyboard: TextInputType.emailAddress),
          ),
          gap,
          field('Ulica i numer (na wsi sam numer)', street, words: true),
          gap,
          pair(
            field(
              'Kod pocztowy',
              zip,
              keyboard: TextInputType.number,
              formatters: zipInput,
            ),
            field('Miejscowość', city, words: true),
            second: 3,
          ),
          gap,
          field('Uwagi (np. kod do bramy, pies)', notes, lines: 3),
          if (error != null) ...[
            gap,
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }
}
