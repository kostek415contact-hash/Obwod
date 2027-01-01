import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

String rating(Verdict v) => switch (v) {
  Verdict.ok => 'Pozytywna',
  Verdict.fail => 'NEGATYWNA',
  Verdict.incomplete => 'Brak danych',
};

typedef PdfRow = ({String lp, Circuit c, Assessment a});

/// Style tekstu wspólne dla wszystkich rozdziałów.
const small = pw.TextStyle(fontSize: 8);
const normal = pw.TextStyle(fontSize: 10);
final strong = pw.TextStyle(fontWeight: pw.FontWeight.bold);

/// Dane jednego protokołu i klocki, z których składają się rozdziały.
class PdfContext {
  PdfContext({
    required this.protocol,
    required this.client,
    required this.setting,
    required this.logo,
    required this.attachments,
    required this.pictures,
    required this.pages,
    required pw.ThemeData theme,
  }) : doc = pw.Document(theme: theme);

  final Protocol protocol;
  final Client? client;
  final String Function(String) setting;
  final Uint8List? logo;
  final List<(String, Uint8List)> attachments;

  /// Zdjęcia i rysunki z protokołu: (podpis, plik).
  final List<(String, Uint8List)> pictures;

  /// Numery stron rozdziałów, do spisu treści.
  final Map<String, int> pages;
  final pw.Document doc;

  late final d = DateTime.fromMillisecondsSinceEpoch(protocol.createdAt);
  late final date =
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  late final number = protocol.number.isEmpty ? '' : 'Prot ${protocol.number}';
  late final image = logo == null ? null : pw.MemoryImage(logo!);
  late final next = protocol.nextDate.isEmpty ? '-' : protocol.nextDate;
  late final place = [
    protocol.title,
    protocol.place.isEmpty ? client?.fullAddress ?? '' : protocol.place,
  ].where((s) => s.isNotEmpty).join('\n');
  late final company = setting('company').isEmpty
      ? protocol.inspector
      : setting('company');
  late final contact = [
    setting('address'),
    if (setting('phone').isNotEmpty) 'tel. ${setting('phone')}',
    if (setting('email').isNotEmpty) 'e-mail: ${setting('email')}',
    if (setting('nip').isNotEmpty) 'NIP ${setting('nip')}',
  ].where((s) => s.isNotEmpty).toList();
  late final people = [
    if (protocol.inspector.isNotEmpty) protocol.inspector,
    if (protocol.supervisor.isNotEmpty) protocol.supervisor,
  ].join('; ');

  late final all = <PdfRow>[
    for (final (i, c) in protocol.ordered.indexed)
      (lp: '${i + 1}', c: c, a: protocol.assessCircuit(c)),
  ];
  late final rcds = all.where((r) => r.c.testsRcd).toList();

  /// Numery różnicówek, te same co na ekranie.
  late final rcdNo = rcdNumbers(protocol.circuits);
  late final manyBoards = boardsOf(protocol.circuits).length > 1;

  /// Nazwa punktu, przy kilku rozdzielnicach z jej nazwą.
  String named(Circuit c) =>
      manyBoards ? '${c.name} [${boardName(c.board)}]'.trim() : c.name;

  /// Lp. punktów stojących za różnicówką [device].
  String behind(Circuit device) => [
    for (final r in all)
      if (r.c.id != device.id &&
          rcdSource(protocol.circuits, r.c)?.id == device.id)
        r.lp,
  ].join(', ');
  late final insulated = all.where((r) => !r.c.isoShared).toList();
  late final continuity = all.where((r) => r.c.pe != null).toList();
  late final phaseNeutral = all.where((r) => r.c.zn != null).toList();
  late final zlnTitle =
      'Pętla zwarcia L-N, ochrona przed prądem zwarciowym (PN-HD 60364-4-43)';
  late final rooms = {for (final r in all) placeName(r.c.level, r.c.room)};
  late final nets = protocol.usedNetworks;

  /// Układy, w których jest co pokazać w tabeli pętli.
  late final loopNets = [
    for (final n in nets)
      if (on(n).isNotEmpty) n,
  ];
  String loopTitle(String net) =>
      '($net) Badanie ochrony przed porażeniem przez samoczynne wyłączenie';
  List<PdfRow> on(String net) => all
      .where(
        (r) =>
            protocol.networkOf(r.c) == net && !(r.c.noLoop && r.c.zs == null),
      )
      .toList();
  late final rcdTitle = 'Badanie wyłączników różnicowoprądowych';
  late final isoTitle = 'Badanie rezystancji izolacji';
  late final peTitle = 'Badanie ciągłości przewodów ochronnych';
  late final titles = [
    if (all.isNotEmpty) ...[
      for (final n in loopNets) loopTitle(n),
      if (phaseNeutral.isNotEmpty) zlnTitle,
      if (rcds.isNotEmpty) rcdTitle,
      isoTitle,
      if (continuity.isNotEmpty) peTitle,
    ],
  ];

  /// Zapamiętuje stronę, na której zaczyna się rozdział.
  pw.Widget mark(String name) => pw.Builder(
    builder: (context) {
      pages[name] = context.pageNumber;
      return pw.SizedBox();
    },
  );

  pw.Widget bar(String text, {double size = 11}) => pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(bottom: 4),
    padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2),
    decoration: pw.BoxDecoration(border: pw.Border.all(width: 1)),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold),
    ),
  );

  /// Ramka z cieniem jak na stronie z orzeczeniem.
  pw.Widget box(pw.Widget child) => pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(bottom: 16),
    decoration: const pw.BoxDecoration(color: PdfColors.grey500),
    padding: const pw.EdgeInsets.only(right: 3, bottom: 3),
    child: pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(width: 1),
      ),
      child: child,
    ),
  );

  pw.Widget labelled(String label, String value) => pw.RichText(
    text: pw.TextSpan(
      style: normal,
      children: [
        pw.TextSpan(text: '$label: ', style: strong),
        pw.TextSpan(text: value),
      ],
    ),
  );

  pw.Widget check(String label, bool on) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Container(
        width: 8,
        height: 8,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(border: pw.Border.all(width: .7)),
        child: on
            ? pw.Container(width: 4.5, height: 4.5, color: PdfColors.black)
            : null,
      ),
      pw.SizedBox(width: 4),
      pw.Text(label, style: small),
    ],
  );

  pw.Widget grid(
    List<String>? headers,
    List<List<String>> data, {
    Map<int, pw.TableColumnWidth>? widths,
    double size = 7.5,
    int? left = 2,
  }) => pw.TableHelper.fromTextArray(
    headers: headers,
    headerCount: headers == null ? 0 : 1,
    data: data,
    columnWidths: widths,
    headerStyle: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold),
    cellStyle: pw.TextStyle(fontSize: size),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey400),
    headerAlignment: pw.Alignment.center,
    cellAlignment: pw.Alignment.center,
    cellAlignments: left == null ? null : {left: pw.Alignment.centerLeft},
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 2),
    border: pw.TableBorder.all(width: .5),
  );

  static const nameWidths = {
    0: pw.FixedColumnWidth(18),
    1: pw.FixedColumnWidth(36),
    2: pw.FlexColumnWidth(3),
  };

  Iterable<pw.Widget> byRoom(
    List<PdfRow> rows,
    pw.Widget Function(List<PdfRow>) table,
  ) sync* {
    for (final room in rooms) {
      final part = rows
          .where((r) => placeName(r.c.level, r.c.room) == room)
          .toList();
      if (part.isEmpty) continue;
      // nazwa pomieszczenia nie może zostać sama na dole strony
      yield pw.NewPage(freeSpace: 70);
      yield pw.SizedBox(height: 4);
      yield bar(room.isEmpty ? 'Obiekt' : room, size: 9);
      yield table(part);
    }
  }
}
