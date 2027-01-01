import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'package:obwod/core/util/dates.dart';
import 'package:obwod/core/ui/sheets.dart';
import 'package:obwod/modules/protocols/data/reminders.dart';
import 'package:obwod/modules/protocols/data/protocol_files.dart';

/// Zdjęcie albo PDF, do skanów i załączników.
const scanFiles = XTypeGroup(
  label: 'Zdjęcie lub PDF',
  extensions: ['jpg', 'jpeg', 'png', 'pdf'],
  mimeTypes: ['image/jpeg', 'image/png', 'application/pdf'],
);

/// Wynik okna: wpisane wartości i to, co zrobić ze skanem.
typedef Entry = ({List<String> values, Uint8List? scan, bool removeScan});

/// Jedno okno na osobę i na miernik: nazwa, numer, data i skan.
/// [labels] to trzy pola; ostatnie jest datą z kalendarzem.
Future<Entry?> editEntry(
  BuildContext context, {
  required String title,
  required List<String> labels,
  required List<String> values,
  required String scanName,
  required bool hasScan,
  required String? Function(List<String>) validate,
  required int validMonths,
}) => showSheet<Entry>(
  context,
  (_) => _EntrySheet(
    title,
    labels,
    values,
    scanName,
    hasScan,
    validate,
    validMonths,
  ),
  width: 520,
);

class _EntrySheet extends StatefulWidget {
  const _EntrySheet(
    this.title,
    this.labels,
    this.values,
    this.scanName,
    this.hasScan,
    this.validate,
    this.validMonths,
  );
  final int validMonths;
  final String title, scanName;
  final List<String> labels, values;
  final bool hasScan;
  final String? Function(List<String>) validate;
  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  late final fields = [
    for (final v in widget.values) TextEditingController(text: v),
  ];
  final issued = TextEditingController();
  Uint8List? scan;
  bool removed = false;
  String? fileName, error;

  @override
  void dispose() {
    for (final c in fields) {
      c.dispose();
    }
    issued.dispose();
    super.dispose();
  }

  bool get attached => scan != null || (widget.hasScan && !removed);

  Future<void> pickScan() async {
    final picked = await openFile(acceptedTypeGroups: [scanFiles]);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      if (ProtocolFiles.isImage(bytes) || ProtocolFiles.isPdf(bytes)) {
        scan = bytes;
        fileName = picked.name;
        removed = false;
        error = null;
      } else {
        error = 'Wybierz zdjęcie JPG, PNG albo plik PDF.';
      }
    });
  }

  Future<void> pickDate(TextEditingController target) async {
    final now = DateTime.now();
    final first = DateTime(now.year - 10);
    final last = DateTime(now.year + 15, 12, 31);
    final set = parseDay(target.text);
    final d = await showDatePicker(
      context: context,
      initialDate: set == null || set.isBefore(first) || set.isAfter(last)
          ? now
          : set,
      firstDate: first,
      lastDate: last,
    );
    if (d == null || !mounted) return;
    String two(int v) => v.toString().padLeft(2, '0');
    target.text = '${two(d.day)}.${two(d.month)}.${d.year}';
    if (target == issued) from(target.text);
  }

  void submit() {
    final values = [for (final c in fields) c.text.trim()];
    final e =
        widget.validate(values) ??
        (values[2].isNotEmpty && parseDay(values[2]) == null
            ? 'Data w formacie dd.mm.rrrr.'
            : null);
    if (e != null) {
      setState(() => error = e);
    } else {
      Navigator.pop<Entry>(context, (
        values: values,
        scan: scan,
        removeScan: removed,
      ));
    }
  }

  /// Data wydania świadectwa: sama nie jest zapisywana, wylicza „ważne do”.
  void from(String text) {
    if (!RegExp(r'^\s*\d{1,2}\.\d{1,2}\.\d{4}\s*$').hasMatch(text)) return;
    final day = parseDay(text.trim());
    if (day == null) return;
    fields[2].text = formatDay(
      DateTime(
        day.year,
        day.month + widget.validMonths,
        day.day,
      ).millisecondsSinceEpoch,
    );
  }

  Widget field(int i) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      controller: fields[i],
      autofocus: i == 0,
      autocorrect: false,
      textCapitalization: i == 0
          ? TextCapitalization.words
          : TextCapitalization.characters,
      keyboardType: i == 2 ? TextInputType.datetime : null,
      onSubmitted: (_) => submit(),
      decoration: InputDecoration(
        labelText: widget.labels[i],
        suffixIcon: i == 2
            ? IconButton(
                icon: const Icon(Icons.calendar_month),
                tooltip: 'Wybierz datę',
                onPressed: () => pickDate(fields[i]),
              )
            : null,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: widget.title,
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Anuluj'),
      ),
      mainButton(context, 'Zapisz', submit),
    ],
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        for (var i = 0; i < fields.length; i++) ...[
          if (i == 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: issued,
                keyboardType: TextInputType.datetime,
                onChanged: from,
                decoration: InputDecoration(
                  labelText:
                      'Wydane dnia (wylicza termin: '
                      '${widget.validMonths == 12 ? 'rok' : '5 lat'})',
                  hintText: 'dd.mm.rrrr',
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_month),
                    tooltip: 'Wybierz datę wydania',
                    onPressed: () => pickDate(issued),
                  ),
                ),
              ),
            ),
          field(i),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: pickScan,
                icon: Icon(attached ? Icons.check : Icons.attach_file),
                label: Text(
                  fileName ??
                      (attached
                          ? 'Zmień skan'
                          : 'Dodaj ${widget.scanName} (zdjęcie lub PDF)'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (attached)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Usuń skan',
                onPressed: () => setState(() {
                  scan = null;
                  fileName = null;
                  removed = true;
                }),
              ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
  );
}
