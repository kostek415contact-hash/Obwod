import 'package:obwod/modules/protocols/data/protocols.dart';

/// Zalecenia z wyliczonych usterek: jedno zdanie na rodzaj, z numerami punktów.
List<String> advice(Protocol p) {
  final loop = <int>[], insulation = <int>[], rcd = <int>[], touch = <int>[];
  final pe = <int>[];
  for (final (i, c) in p.ordered.indexed) {
    final a = p.assessCircuit(c);
    if (a.loop == Verdict.fail) loop.add(i + 1);
    if (a.insulation == Verdict.fail) insulation.add(i + 1);
    if (a.rcd == Verdict.fail) rcd.add(i + 1);
    if (a.continuity == Verdict.fail) pe.add(i + 1);
    if (c.testsRcd && (c.touch ?? 0) > 50) touch.add(i + 1);
  }
  String line(List<int> points, String text) =>
      '${points.length == 1 ? 'Punkt' : 'Punkty'} ${points.join(', ')}: $text';
  return [
    if (loop.isNotEmpty)
      line(
        loop,
        'sprawdzić ciągłość przewodu ochronnego i zaciski oraz dobór '
        'zabezpieczenia i przekrój przewodu, następnie powtórzyć pomiar pętli '
        'zwarcia.',
      ),
    if (insulation.isNotEmpty)
      line(
        insulation,
        'zlokalizować i usunąć uszkodzenie izolacji, do tego czasu nie '
        'załączać obwodu, następnie powtórzyć pomiar.',
      ),
    if (rcd.isNotEmpty)
      line(
        rcd,
        'sprawdzić połączenia i w razie potrzeby wymienić wyłącznik '
        'różnicowoprądowy, następnie powtórzyć badanie.',
      ),
    if (pe.isNotEmpty)
      line(
        pe,
        'sprawdzić połączenia przewodu ochronnego i zaciski, następnie '
        'powtórzyć pomiar ciągłości.',
      ),
    if (touch.isNotEmpty)
      line(touch, 'sprawdzić uziemienie i połączenia wyrównawcze.'),
  ];
}
