import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Na telefonie zamiast klawiatury systemowej pokazujemy własne, duże klawisze.
bool get usesKeypad =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Dopisuje znak tak, żeby wynik dalej dał się odczytać jako liczbę.
String typed(String text, String key) => switch (key) {
  '⌫' => text.isEmpty ? '' : text.substring(0, text.length - 1),
  ',' =>
    text.contains(',') || text.contains('.')
        ? text
        : text.isEmpty || text == '>'
        ? '${text}0,'
        : '$text,',
  _ => text.length >= 8 ? text : '$text$key',
};

class Keypad extends StatelessWidget {
  const Keypad(this.onKey, {super.key});
  final ValueChanged<String> onKey;

  @override
  Widget build(BuildContext context) {
    // na niskim ekranie klawisze są niższe, żeby został widoczny wynik
    final height = MediaQuery.sizeOf(context).height < 700 ? 42.0 : 54.0;
    return Column(
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          [',', '0', '⌫'],
        ])
          Row(
            children: [
              for (final k in row)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    // pole z odczytem nie traci kursora
                    child: ExcludeFocus(
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: Size.fromHeight(height),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () => onKey(k),
                        child: Text(k, style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
