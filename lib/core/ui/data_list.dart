import 'package:flutter/material.dart';

/// Od tej szerokości listy są tabelami.
const tableFrom = 1000.0;

/// Kolumna tabeli: nagłówek i szerokość; bez szerokości dzieli resztę.
typedef ListColumn = ({String label, double? width, int flex});

ListColumn column(String label, {double? width, int flex = 1}) =>
    (label: label, width: width, flex: flex);

/// Wiersz tabeli albo, bez [cells], jej nagłówek.
class TableLine extends StatelessWidget {
  const TableLine(this.columns, {this.cells, this.onTap, this.end, super.key});
  final List<ListColumn> columns;
  final List<Widget>? cells;
  final VoidCallback? onTap;

  /// Przycisk na końcu wiersza.
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final values =
        cells ??
        [
          for (final c in columns)
            Text(c.label, style: const TextStyle(fontWeight: FontWeight.bold)),
        ];
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 2),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          child: Row(
            children: [
              for (final (i, c) in columns.indexed)
                if (c.width case final w?)
                  SizedBox(width: w, child: values[i])
                else
                  Expanded(flex: c.flex, child: values[i]),
              SizedBox(width: 48, height: 40, child: end),
            ],
          ),
        ),
      ),
    );
  }
}

/// Czy ekran jest dość szeroki na układ komputerowy.
bool isWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= tableFrom;

/// Kolumny obok siebie, każda przewija się osobno. [flex] to ich proporcje.
class Columns extends StatelessWidget {
  const Columns(this.columns, {this.flex, super.key});
  final List<List<Widget>> columns;
  final List<int>? flex;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, children) in columns.indexed)
        Expanded(
          flex: flex?[i] ?? 1,
          child: FocusTraversalGroup(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
    ],
  );
}
