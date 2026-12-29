import 'package:flutter/services.dart';

List<TextInputFormatter> _only(String chars) => [
  FilteringTextInputFormatter.allow(RegExp('[$chars]')),
];

/// Kwoty, ilości i wyniki pomiarów: bez liter.
final decimalInput = _only(r'0-9,. ');

/// Liczba, która może być ujemna (zmiana cen o procent).
final signedInput = _only(r'0-9,.\-−');
final phoneInput = _only(r'0-9+() \-');
final timeInput = [..._only(r'0-9:.'), _TimeFormatter()];
final digitsOnly = _only(r'0-9');
final noSpaces = [FilteringTextInputFormatter.deny(RegExp(r'\s'))];
final zipInput = [..._only(r'0-9\-'), _ZipFormatter()];

/// Izolacja bywa wpisywana jako „>999”.
final insulationInput = _only(r'0-9,.> ');
final nipInput = _only(r'0-9 \-');

TextEditingValue _text(String s) => TextEditingValue(
  text: s,
  selection: TextSelection.collapsed(offset: s.length),
);

/// Klawiatura liczbowa nie ma dwukropka: „1518” samo zmienia się w „15:18”,
/// a „915” w „9:15”.
class _TimeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final t = v.text;
    if (t.length < 3 || t.contains(':') || t.contains('.')) return v;
    if (t.length > 4) return old;
    final hours = int.parse(t.substring(0, 2)) > 23 ? 1 : 2;
    return _text('${t.substring(0, hours)}:${t.substring(hours)}');
  }
}

/// Kod pocztowy 00-000: kreska wstawia się sama.
class _ZipFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    var digits = v.text.replaceAll('-', '');
    if (digits.length > 5) digits = digits.substring(0, 5);
    // przy kasowaniu nie dokładamy z powrotem samej kreski
    return _text(
      digits.length <= 2
          ? digits
          : '${digits.substring(0, 2)}-${digits.substring(2)}',
    );
  }
}
