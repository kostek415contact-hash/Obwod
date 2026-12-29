import 'package:flutter/material.dart';

/// Jeden wiersz historii klienta.
typedef Work = ({
  int day,
  String what,
  String state,
  String amount,
  VoidCallback open,
  VoidCallback delete,
});

/// Wyceny i protokoły klienta w jednej tabeli, od najnowszych.
class HistoryTable extends StatelessWidget {
  const HistoryTable(this.rows, {required this.date, super.key});
  final List<Work> rows;
  final String Function(int) date;

  Widget row(
    Widget day,
    Widget what,
    Widget state,
    Widget amount,
    Widget end,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
    child: Row(
      children: [
        SizedBox(width: 100, child: day),
        Expanded(flex: 3, child: what),
        Expanded(flex: 2, child: state),
        SizedBox(width: 130, child: amount),
        SizedBox(width: 48, child: end),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    const bold = TextStyle(fontWeight: FontWeight.bold);
    return Card(
      child: Column(
        children: [
          row(
            const Text('Data', style: bold),
            const Text('Praca', style: bold),
            const Text('Stan', style: bold),
            const Text('Kwota', style: bold, textAlign: TextAlign.right),
            const SizedBox(height: 32),
          ),
          for (final w in [
            ...rows,
          ]..sort((a, b) => b.day.compareTo(a.day))) ...[
            const Divider(height: 1),
            InkWell(
              onTap: w.open,
              child: row(
                Text(date(w.day)),
                Text(w.what),
                Text(w.state),
                Text(w.amount, textAlign: TextAlign.right),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Usuń',
                  onPressed: w.delete,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
