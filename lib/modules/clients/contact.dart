import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'clients.dart';

/// Adres do wybierania numeru albo null, gdy w polu nie ma numeru.
Uri? phoneUri(String phone) {
  // z kilku numerów bierzemy pierwszy
  final number = phone
      .split(RegExp(r'[,;/]'))
      .first
      .replaceAll(RegExp(r'[^\d+]'), '');
  return number.length < 3 ? null : Uri(scheme: 'tel', path: number);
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
    final map = client.address.trim().isEmpty
        ? null
        : mapUri(client.address, mobile: mobile);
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
