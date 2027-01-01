import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/modules/protocols/data/rcd_tree.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';

import 'package:obwod/modules/protocols/pdf/context.dart';

/// wyniki
List<pw.Widget> resultsSection(PdfContext x) {
  final protocol = x.protocol;
  final rcds = x.rcds;
  final insulated = x.insulated;
  final continuity = x.continuity;
  final rcdTitle = x.rcdTitle;
  final isoTitle = x.isoTitle;
  final peTitle = x.peTitle;
  final mark = x.mark;
  final bar = x.bar;
  final grid = x.grid;
  final byRoom = x.byRoom;
  const nameWidths = PdfContext.nameWidths;
  // w TN-C przewód N i PE to zawsze jeden PEN
  bool hasPen(PdfRow r) => r.c.pen || protocol.networkOf(r.c) == 'TN-C';
  return [
    mark('wyniki'),
    bar('Wyniki pomiarowe', size: 13),
    for (final net in x.loopNets) ...[
      if (net != x.loopNets.first) pw.SizedBox(height: 12),
      pw.NewPage(freeSpace: 100),
      mark(x.loopTitle(net)),
      bar(x.loopTitle(net), size: 9),
      pw.Text(
        'Un = ${formatNumber(protocol.u0, 0)} V, UL = 50 V, ta = ${net == 'TT' ? 200 : 400} ms'
        '${protocol.strict ? ', poprawka 2/3' : ''}',
        style: small,
      ),
      ...byRoom(
        x.on(net),
        (rows) => grid(
          [
            'Lp.',
            'Symbol',
            'Badany punkt',
            'Wyłącznik',
            'Typ',
            'In [A]',
            'Ia [A]',
            net == 'TT' ? 'Rs [Ω]' : 'Zs [Ω]',
            net == 'TT' ? 'Ra [Ω]' : 'Za [Ω]',
            'Ik [A]',
            'RCD',
            'Ocena',
          ],
          [
            for (final r in rows)
              [
                r.lp,
                r.c.symbol,
                [x.named(r.c), r.c.note].where((s) => s.isNotEmpty).join('\n'),
                r.c.breakerProduct,
                r.c.type,
                formatNumber(r.c.amps),
                formatNumber(r.c.tripCurrent),
                formatNumber(r.c.zs),
                formatNumber(r.a.zsMax),
                formatNumber(r.c.shortCurrent(protocol.u0), 0),
                r.c.testsRcd
                    ? 'RCD${x.rcdNo[r.c.id]}'
                    : rcdMark(protocol.circuits, r.c),
                rating(r.a.loop),
              ],
          ],
          widths: nameWidths,
        ),
      ),
    ],
    if (x.phaseNeutral.isNotEmpty) ...[
      pw.NewPage(freeSpace: 100),
      pw.SizedBox(height: 12),
      mark(x.zlnTitle),
      bar(x.zlnTitle, size: 9),
      pw.Text(
        'Ocena pozytywna, gdy Ik = Un / Z L-N nie jest mniejszy od Ia'
        '${protocol.strict ? ' (z poprawką 2/3)' : ''}.',
        style: small,
      ),
      ...byRoom(
        x.phaseNeutral,
        (rows) => grid(
          [
            'Lp.',
            'Symbol',
            'Badany punkt',
            'Wyłącznik',
            'Typ',
            'In [A]',
            'Ia [A]',
            'Z L-N [Ω]',
            'Ik [A]',
            'Ocena',
          ],
          [
            for (final r in rows)
              [
                r.lp,
                r.c.symbol,
                r.c.name,
                r.c.breakerProduct,
                r.c.type,
                formatNumber(r.c.amps),
                formatNumber(r.c.tripCurrent),
                formatNumber(r.c.zn),
                formatNumber(r.c.shortCurrentN(protocol.u0), 0),
                rating(r.a.loopN!),
              ],
          ],
          widths: nameWidths,
        ),
      ),
    ],
    if (rcds.isNotEmpty) ...[
      pw.NewPage(freeSpace: 100),
      pw.SizedBox(height: 12),
      mark(rcdTitle),
      bar(rcdTitle, size: 9),
      ...byRoom(
        rcds,
        (rows) => grid(
          [
            'Lp.',
            'Nr',
            'Badany punkt',
            'Aparat',
            'Typ',
            'TEST',
            'IΔn [mA]',
            'Ia [mA]',
            'ta [ms]',
            't RCD [ms]',
            'UB [V]',
            'Chroni Lp.',
            'Ocena',
          ],
          [
            for (final r in rows)
              [
                r.lp,
                'RCD${x.rcdNo[r.c.id]}',
                x.named(r.c),
                r.c.rcdProduct,
                '${r.c.rcdType}${r.c.selective ? ' S' : ''}',
                r.c.rcdButton ? 'tak' : 'NIE',
                '${r.c.rcdMa}',
                formatNumber(r.c.rcdTrip, 1),
                r.c.selective ? '130-500' : '300',
                r.c.rcdTimeText,
                formatNumber(r.c.touch, 1),
                x.behind(r.c),
                rating(r.a.rcd!),
              ],
          ],
          widths: nameWidths,
        ),
      ),
    ],
    pw.NewPage(freeSpace: 100),
    pw.SizedBox(height: 12),
    mark(isoTitle),
    bar(isoTitle, size: 9),
    // obwody z PEN mają inne pary żył, więc osobną tabelę
    for (final (phases, pen) in [(1, false), (1, true), (3, false), (3, true)])
      if (insulated.any((r) => r.c.phases == phases && hasPen(r) == pen))
        ...() {
          final group = insulated
              .where((r) => r.c.phases == phases && hasPen(r) == pen)
              .toList();
          final pairs = isolationPairs(phases, 'TN-S', pen: pen);
          // pojedyncza wartość z protokołów sprzed wersji 0.6
          final single = group.any((r) => r.c.iso.isEmpty && r.c.riso != null);
          return byRoom(
            group,
            (rows) => grid(
              [
                'Lp.',
                'Symbol',
                'Nazwa obwodu',
                'U [V]',
                ...pairs,
                if (single) 'Riso',
                'Ra',
                'Ocena',
              ],
              [
                for (final r in rows)
                  [
                    r.lp,
                    r.c.symbol,
                    r.c.name,
                    '${r.c.testVoltage}',
                    for (final p in pairs) r.c.iso[p] ?? '',
                    if (single) r.c.iso.isEmpty ? formatNumber(r.c.riso) : '',
                    formatNumber(minInsulation(r.c)),
                    rating(r.a.insulation!),
                  ],
              ],
              widths: nameWidths,
              size: phases == 3 ? 6.5 : 7.5,
            ),
          );
        }(),
    if (continuity.isNotEmpty) ...[
      pw.NewPage(freeSpace: 100),
      pw.SizedBox(height: 12),
      mark(peTitle),
      bar(peTitle, size: 9),
      ...byRoom(
        continuity,
        (rows) => grid(
          [
            'Lp.',
            'Symbol',
            'Badany punkt',
            'R [Ω]',
            if (x.protocol.peMax != null) 'Ocena',
          ],
          [
            for (final r in rows)
              [
                r.lp,
                r.c.symbol,
                r.c.name,
                formatNumber(r.c.pe),
                if (r.a.continuity case final v?) rating(v),
              ],
          ],
          widths: nameWidths,
        ),
      ),
    ],
  ];
}
