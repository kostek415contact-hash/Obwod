import 'package:obwod/modules/protocols/data/protocols.dart';

/// Zabezpieczenie jednym napisem, np. „B16”.
String breakerLabel(Circuit c) => c.amps == null && c.ia == null
    ? '—'
    : protectionLabel(c.type, formatNumber(c.amps ?? c.ia));
