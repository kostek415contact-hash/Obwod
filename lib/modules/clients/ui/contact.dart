import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:obwod/modules/clients/data/clients.dart';

/// Adres do wybierania numeru albo null, gdy w polu nie ma numeru.
Uri? phoneUri(String phone) {
  // z kilku numerów bierzemy pierwszy
  final number = phone
      .split(RegExp(r'[,;/]'))
      .first
      .replaceAll(RegExp(r'[^\d+]'), '');
  return number.length < 3 ? null : Uri(scheme: 'tel', path: number);
}

/// Komunikat o błędnym numerze albo null. Puste pole jest dozwolone, kilka
/// numerów można rozdzielić przecinkiem.
String? phoneError(String phone) {
  if (phone.trim().isEmpty) return null;
  final numbers = phone
      .split(RegExp(r'[,;/]'))
      .map((n) => n.trim())
      .where((n) => n.isNotEmpty);
  bool ok(String n) {
    if (!RegExp(r'^\+?[\d ()-]+$').hasMatch(n)) return false;
    var digits = n.replaceAll(RegExp(r'\D'), '');
    final abroad = n.startsWith('+') || digits.startsWith('00');
    if (!abroad) return digits.length == 9;
    if (!n.startsWith('+')) digits = digits.substring(2);
    return digits.startsWith('48')
        ? digits.length == 11
        : digits.length >= 8 && digits.length <= 15;
  }

  return numbers.isNotEmpty && numbers.every(ok)
      ? null
      : 'Błędny telefon. Wpisz 9 cyfr albo numer z kierunkowym (+48…).';
}

/// Telefon sam wybiera aplikację z mapami; komputer otwiera mapę w przeglądarce.
Uri mapUri(String address, {required bool mobile}) => mobile
    ? Uri.parse('geo:0,0?q=${Uri.encodeComponent(address)}')
    : Uri.https('www.google.com', '/maps/search/', {
        'api': '1',
        'query': address,
      });

Future<void> _open(BuildContext context, Uri uri) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    ok = false;
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Nie ma czym tego otworzyć.')));
  }
}

/// Przyciski „Zadzwoń” i „Prowadź” dla klienta.
class ContactButtons extends StatelessWidget {
  const ContactButtons(this.client, {super.key, this.compact = false});
  final Client client;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final mobile = Platform.isAndroid || Platform.isIOS;
    final phone = mobile ? phoneUri(client.phone) : null;
    final map = client.fullAddress.trim().isEmpty
        ? null
        : mapUri(client.fullAddress, mobile: mobile);
    Widget button(IconData icon, String label, Uri uri) => compact
        ? IconButton(
            icon: Icon(icon),
            tooltip: label,
            onPressed: () => _open(context, uri),
          )
        : OutlinedButton.icon(
            icon: Icon(icon),
            label: Text(label),
            onPressed: () => _open(context, uri),
          );
    return Wrap(
      spacing: compact ? 0 : 8,
      children: [
        if (phone != null) button(Icons.call, 'Zadzwoń', phone),
        if (map != null) button(Icons.directions, 'Prowadź', map),
      ],
    );
  }
}
