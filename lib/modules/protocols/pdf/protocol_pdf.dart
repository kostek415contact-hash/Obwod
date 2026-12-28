import 'dart:math';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

import 'package:obwod/modules/protocols/pdf/context.dart';
import 'package:obwod/modules/protocols/pdf/frame.dart';
import 'package:obwod/modules/protocols/pdf/reference.dart';
import 'package:obwod/modules/protocols/pdf/results.dart';
import 'package:obwod/modules/protocols/pdf/short.dart';
import 'package:obwod/modules/protocols/pdf/summary.dart';
import 'package:obwod/modules/protocols/pdf/surveys.dart';
import 'package:obwod/core/util/pdf_job.dart';

/// Układ znany z programów do protokołów z pomiarów: strona tytułowa,
/// orzeczenie, wyniki, legenda, kryteria, akty prawne, załączniki, informacje,
/// statystyki, terminy i spis treści.
Future<Uint8List> buildProtocolPdf({
  required Protocol protocol,
  required Client? client,
  required String Function(String) setting,
  required ByteData regular,
  required ByteData bold,
  Uint8List? logo,
  List<(String, Uint8List)> attachments = const [],
  List<(String, Uint8List)> pictures = const [],
  Report? progress,
  bool short = false,
}) async {
  final font = pw.Font.ttf(regular), heavy = pw.Font.ttf(bold);
  // spis treści potrzebuje numerów stron: pierwszy przebieg je zbiera
  final pages = <String, int>{};
  pw.Document layout(void Function() onPage) => _layout(
    protocol: protocol,
    client: client,
    setting: setting,
    theme: pw.ThemeData.withFont(base: font, bold: heavy),
    logo: logo,
    attachments: attachments,
    pictures: pictures,
    pages: pages,
    onPage: onPage,
    short: short,
  );

  // Stopka powstaje raz na stronę przy układaniu i raz przy rysowaniu,
  // więc z liczby jej wywołań wynika postęp.
  var total = 0;
  progress?.call(.1);
  layout(() => total++);
  progress?.call(.35);
  var calls = 0;
  final doc = layout(() {
    if (++calls <= total) {
      progress?.call(.35 + .25 * calls / total);
    } else {
      progress?.call(.6 + .35 * min(1, (calls - total) / total));
    }
  });
  final bytes = await doc.save();
  progress?.call(1);
  return bytes;
}

/// To samo co [buildProtocolPdf], jako praca dla osobnego wątku.
PdfJob protocolPdfJob({
  required Protocol protocol,
  required Client? client,
  required Map<String, String> settings,
  required ByteData regular,
  required ByteData bold,
  required Uint8List? logo,
  required List<(String, Uint8List)> attachments,
  List<(String, Uint8List)> pictures = const [],
  bool short = false,
}) =>
    (report) => buildProtocolPdf(
      protocol: protocol,
      client: client,
      setting: (key) => settings[key] ?? '',
      regular: regular,
      bold: bold,
      logo: logo,
      attachments: attachments,
      pictures: pictures,
      progress: report,
      short: short,
    );

pw.Document _layout({
  required Protocol protocol,
  required Client? client,
  required String Function(String) setting,
  required pw.ThemeData theme,
  required Uint8List? logo,
  required List<(String, Uint8List)> attachments,
  required List<(String, Uint8List)> pictures,
  required Map<String, int> pages,
  required void Function() onPage,
  required bool short,
}) {
  final x = PdfContext(
    protocol: protocol,
    client: client,
    setting: setting,
    theme: theme,
    logo: logo,
    attachments: attachments,
    pictures: pictures,
    pages: pages,
  );
  if (short) {
    addShortPages(x, onPage);
    return x.doc;
  }
  addCoverPages(x);
  x.doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(30),
      maxPages: 300,
      header: (_) => pageHeader(x),
      footer: (c) {
        onPage();
        return pageFooter(x, c);
      },
      build: (_) {
        // bez punktów nie ma tabel, legendy ani statystyk
        final measured = protocol.circuits.isNotEmpty;
        final chapters = [
          if (measured) resultsSection(x),
          if (surveysOf(protocol).isNotEmpty) surveysSection(x),
          if (pictures.isNotEmpty) picturesSection(x),
          if (measured) legendSection(x),
          if (measured) criteriaSection(x),
          actsSection(x),
          if (attachments.isNotEmpty) attachedSection(x),
          informationSection(x),
          if (measured) statisticsSection(x),
          deadlinesSection(x),
          contentsSection(x),
        ];
        return [
          for (final (i, chapter) in chapters.indexed) ...[
            if (i > 0) pw.NewPage(),
            ...chapter,
          ],
        ];
      },
    ),
  );
  return x.doc;
}
