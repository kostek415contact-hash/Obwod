import 'package:flutter/services.dart';

List<TextInputFormatter> _only(String chars) => [
  FilteringTextInputFormatter.allow(RegExp('[$chars]')),
];

/// Kwoty, ilości i wyniki pomiarów: bez liter.
final decimalInput = _only(r'0-9,. ');

/// Liczba, która może być ujemna (zmiana cen o procent).
final signedInput = _only(r'0-9,.\-−');
final phoneInput = _only(r'0-9+() \-');
final timeInput = _only(r'0-9:.');

/// Izolacja bywa wpisywana jako „>999”.
final insulationInput = _only(r'0-9,.> ');
final nipInput = _only(r'0-9 \-');
