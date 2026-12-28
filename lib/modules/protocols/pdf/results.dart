import 'package:pdf/widgets.dart' as pw;

import 'package:obwod/modules/protocols/data/protocols.dart';

import 'package:obwod/modules/protocols/pdf/context.dart';

/// wyniki
List<pw.Widget> resultsSection(PdfContext x) {
  final protocol = x.protocol;
  final all = x.all;
  final rcds = x.rcds;
  final insulated = x.insulated;
  final continuity = x.continuity;
  final net = x.net;
  final loopTitle = x.loopTitle;
  final rcdTitle = x.rcdTitle;
  final isoTitle = x.isoTitle;
  final peTitle = x.peTitle;
  final mark = x.mark;
  final bar = x.bar;
  final grid = x.grid;
  final byRoom = x.byRoom;
  const nameWidths = PdfContext.nameWidths;
  return [
    mark('wyniki'),
    bar('Wyniki pomiarowe', size: 13),
    mark(loopTitle),
    bar(loopTitle, size: 9),
    pw.Text(
      'Un = ${formatNumber(protocol.u0, 0)} V, UL = 50 V, ta = ${net == 'TT' ? 200 : 400} ms'
      '${protocol.strict ? ', poprawka 2/3' : ''}',
      style: small,
    ),
    ...byRoom(
      all,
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
          'Ocena',
        ],
        [
          for (final r in rows)
            [
              r.lp,
              r.c.symbol,
              [r.c.name, r.c.note].where((s) => s.isNotEmpty).join('\n'),
              r.c.breaker,
              r.c.type,
              formatNumber(r.c.amps),
              formatNumber(r.c.tripCurrent),
              formatNumber(r.c.zs),
              formatNumber(r.a.zsMax),
              formatNumber(r.c.shortCurrent(protocol.u0), 0),
              rating(r.a.loop),
            ],
        ],
        widths: nameWidths,
      ),
    ),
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
            'Symbol',
            'Badany punkt',
            'Typ',
            'TEST',
            'IΔn [mA]',
            'Ia [mA]',
            'ta [ms]',
            't RCD [ms]',
            'UB [V]',
            'Ocena',
          ],
          [
            for (final r in rows)
              [
                r.lp,
                r.c.symbol,
                r.c.name,
                '${r.c.rcdType}${r.c.selective ? ' S' : ''}',
                r.c.rcdButton ? 'tak' : 'NIE',
                '${r.c.rcdMa}',
                formatNumber(r.c.rcdTrip, 1),
                r.c.selective ? '130-500' : '300',
                formatNumber(r.c.rcdTime, 0),
                formatNumber(r.c.touch, 1),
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
      if (insulated.any((r) => r.c.phases == phases && r.c.pen == pen))
        ...() {
          final group = insulated
              .where((r) => r.c.phases == phases && r.c.pen == pen)
              .toList();
          final pairs = isolationPairs(phases, net, pen: pen);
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
          ['Lp.', 'Symbol', 'Badany punkt', 'R [Ω]'],
          [
            for (final r in rows)
              [r.lp, r.c.symbol, r.c.name, formatNumber(r.c.pe)],
          ],
          widths: nameWidths,
        ),
      ),
    ],
  ];
}
