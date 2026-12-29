import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/core/util/legal.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

import 'package:obwod/modules/protocols/pdf/context.dart';

/// informacje o instalacji
List<pw.Widget> informationSection(PdfContext x) {
  final protocol = x.protocol;
  final setting = x.setting;
  final company = x.company;
  final mark = x.mark;
  final bar = x.bar;
  final labelled = x.labelled;
  final grid = x.grid;
  List<pw.Widget> section(String title, String value) => [
    pw.SizedBox(height: 8),
    bar(title, size: 10),
    pw.Text(value.isEmpty ? 'Brak' : value, style: normal),
  ];
  pw.TableRow signed(String name, String cert, String role) => pw.TableRow(
    children: [
      for (final v in [name, cert, role, ''])
        pw.Container(
          height: 60,
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.all(3),
          child: pw.Text(v, style: small, textAlign: pw.TextAlign.center),
        ),
    ],
  );
  String cert(String role) => [
    protocol.text('${role}Cert'),
    if (protocol.text('${role}Valid') case final until when until.isNotEmpty)
      'ważne do $until',
  ].where((s) => s.isNotEmpty).join('\n');
  return [
    mark('informacje'),
    bar('Informacje o instalacji', size: 12),
    labelled('Nazwisko inspektora', protocol.supervisor),
    labelled('Opis prac instalacyjnych', protocol.text('works')),
    pw.SizedBox(height: 8),
    bar('Osoby wykonujące pomiary', size: 10),
    pw.Table(
      border: pw.TableBorder.all(width: .5),
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey400),
          children: [
            for (final h in [
              'Imię i nazwisko',
              'Numer uprawnień',
              'Stanowisko',
              'Podpis',
            ])
              pw.Padding(
                padding: const pw.EdgeInsets.all(3),
                child: pw.Center(
                  child: pw.Text(
                    h,
                    style: pw.TextStyle(
                      fontSize: 8,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
        signed(protocol.inspector, cert('inspector'), 'Wykonujący'),
        signed(protocol.supervisor, cert('supervisor'), 'Sprawdzający'),
        if (protocol.signed case final sign?)
          pw.TableRow(
            children: [
              for (final v in [sign.name, sign.date, 'Odbiorca'])
                pw.Container(
                  height: 60,
                  alignment: pw.Alignment.center,
                  padding: const pw.EdgeInsets.all(3),
                  child: pw.Text(
                    v,
                    style: small,
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              pw.Container(
                height: 60,
                padding: const pw.EdgeInsets.all(3),
                child: pw.SvgImage(svg: sign.svg),
              ),
            ],
          ),
      ],
    ),
    if (protocol.approvalLine.isNotEmpty) ...[
      pw.SizedBox(height: 4),
      pw.Text(protocol.approvalLine, style: small),
    ],
    if (protocol.signed != null) ...[
      pw.SizedBox(height: 3),
      pw.Text(signatureScope, style: small),
      pw.Text(
        privacyNotice(
          [company, setting('address')].where((s) => s.isNotEmpty).join(', '),
        ),
        style: small,
      ),
    ],
    pw.SizedBox(height: 8),
    bar('Identyfikacja użytych przyrządów', size: 10),
    grid(
      ['Producent i model', 'Numer seryjny', 'Następne wzorcowanie'],
      [
        [
          protocol.meter,
          protocol.text('meterSerial'),
          protocol.text('meterCalibration'),
        ],
      ],
      left: null,
      size: 8,
    ),
    ...section('Stwierdzone usterki', faults(protocol).join('\n')),
    ...section('Uwagi do orzeczenia', protocol.notes),
    ...section('Ograniczenia przy pomiarach', protocol.text('limitations')),
    ...section(
      'Niezgodności z aktualnie obowiązującymi normami',
      protocol.text('deviations'),
    ),
  ];
}

List<pw.Widget> statisticsSection(PdfContext x) {
  final all = x.all;
  final rcds = x.rcds;
  final rooms = x.rooms;
  final rcdTitle = x.rcdTitle;
  final isoTitle = x.isoTitle;
  final mark = x.mark;
  final bar = x.bar;
  final tests = <(String, List<Verdict>)>[
    for (final n in x.loopNets)
      (x.loopTitle(n), [for (final r in x.on(n)) r.a.loop]),
    if (rcds.isNotEmpty) (rcdTitle, [for (final r in rcds) r.a.rcd!]),
    (isoTitle, [for (final r in x.insulated) r.a.insulation!]),
  ];
  final verdicts = [for (final r in all) r.a.verdict];
  int count(List<Verdict> list, Verdict v) => list.where((e) => e == v).length;
  pw.Widget item(String text) =>
      pw.Bullet(text: text, style: normal, bulletSize: 3);
  return [
    mark('statystyki'),
    bar('Statystyki', size: 12),
    for (var i = 0; i < tests.length; i++) ...[
      pw.Text('${i + 1}. ${tests[i].$1}', style: strong),
      pw.SizedBox(height: 3),
      item('Punktów pomiarowych: ${tests[i].$2.length}'),
      item('Pozytywnych wyników: ${count(tests[i].$2, Verdict.ok)}'),
      pw.SizedBox(height: 6),
    ],
    pw.Text('Podsumowanie:', style: strong),
    pw.SizedBox(height: 3),
    item('Obwodów: ${all.length}'),
    item('Obwodów 1-fazowych: ${all.where((r) => r.c.phases == 1).length}'),
    item('Obwodów 3-fazowych: ${all.where((r) => r.c.phases == 3).length}'),
    item('Pozytywnych: ${count(verdicts, Verdict.ok)}'),
    item('Negatywnych: ${count(verdicts, Verdict.fail)}'),
    item('Nieustalonych: ${count(verdicts, Verdict.incomplete)}'),
    item('Liczba uwag: ${all.where((r) => r.c.note.isNotEmpty).length}'),
    item(
      'Przebadano pomieszczeń / rozdzielnic: ${rooms.where((r) => r.isNotEmpty).length}',
    ),
  ];
}

List<pw.Widget> deadlinesSection(PdfContext x) {
  final next = x.next;
  final titles = x.titles;
  final mark = x.mark;
  final bar = x.bar;
  return [
    mark('terminy'),
    bar('Zalecane terminy kolejnych badań', size: 12),
    for (final (name, indent) in [
      ('1. Obiekt', 0.0),
      for (final t in titles) ('- $t', 14.0),
      for (final s in surveysOf(x.protocol))
        if (s.isChecklist || s.table) ('- ${s.title}', 14.0),
    ])
      pw.Padding(
        padding: pw.EdgeInsets.only(left: indent, bottom: 2),
        child: pw.Row(
          children: [
            pw.Expanded(child: pw.Text(name, style: normal)),
            pw.Text(next, style: normal),
          ],
        ),
      ),
  ];
}

List<pw.Widget> contentsSection(PdfContext x) {
  final pages = x.pages;
  final titles = x.titles;
  final attachments = x.attachments;
  final bar = x.bar;
  final chapters = <(String, String)>[
    if (titles.isNotEmpty) ('Wyniki pomiarowe', 'wyniki'),
    for (final t in titles) ('      $t', t),
    for (final s in surveysOf(x.protocol)) (s.title, 'survey:${s.id}'),
    if (x.pictures.isNotEmpty) ('Zdjęcia i rysunki', 'zdjecia'),
    if (titles.isNotEmpty) ...[
      ('Legenda', 'legenda'),
      ('Warunki prób i kryteria oceny', 'warunki'),
    ],
    ('Akty prawne', 'akty'),
    if (attachments.isNotEmpty) ('Załączniki', 'zalaczniki'),
    ('Informacje o instalacji', 'informacje'),
    if (titles.isNotEmpty) ('Statystyki', 'statystyki'),
    ('Zalecane terminy kolejnych badań', 'terminy'),
  ];
  return [
    bar('Spis treści', size: 12),
    for (final (title, key) in chapters)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text(title, style: normal),
            pw.Expanded(
              child: pw.Container(
                margin: const pw.EdgeInsets.fromLTRB(4, 0, 4, 2),
                height: .5,
                color: PdfColors.grey600,
              ),
            ),
            pw.Text('${pages[key] ?? ''}', style: normal),
          ],
        ),
      ),
  ];
}

/// Skany dołączone na końcu dokumentu.
List<pw.Widget> attachedSection(PdfContext x) {
  final attachments = x.attachments;
  final mark = x.mark;
  final bar = x.bar;
  return [
    for (var i = 0; i < attachments.length; i++) ...[
      if (i > 0) pw.NewPage(),
      if (i == 0) mark('zalaczniki'),
      bar('Załączniki', size: 12),
      pw.SizedBox(
        height: 620,
        width: double.infinity,
        child: pw.Image(
          pw.MemoryImage(attachments[i].$2),
          fit: pw.BoxFit.contain,
        ),
      ),
      pw.Center(child: pw.Text(attachments[i].$1, style: small)),
    ],
  ];
}

/// Zdjęcia i rysunki, po dwa na stronie.
List<pw.Widget> picturesSection(PdfContext x) {
  final all = x.pictures;
  return [
    for (var i = 0; i < all.length; i += 2) ...[
      if (i > 0) pw.NewPage(),
      if (i == 0) x.mark('zdjecia'),
      x.bar('Zdjęcia i rysunki', size: 12),
      for (var j = i; j < all.length && j < i + 2; j++) ...[
        pw.SizedBox(
          height: 290,
          width: double.infinity,
          child: pw.Image(pw.MemoryImage(all[j].$2), fit: pw.BoxFit.contain),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 3, bottom: 8),
          child: pw.Center(
            child: pw.Text('Fot. ${j + 1}. ${all[j].$1}', style: small),
          ),
        ),
      ],
    ],
  ];
}
