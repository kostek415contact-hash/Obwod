import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/ui/qr_code.dart';
import 'package:obwod/core/ui/sheets.dart';
import 'package:obwod/core/util/dates.dart';
import 'package:obwod/modules/protocols/data/code.dart';
import 'package:obwod/modules/protocols/data/protocols.dart';
import 'package:obwod/modules/protocols/pdf/sticker.dart';
import 'package:obwod/modules/protocols/ui/pdf_choice.dart';

/// Sam kod protokołu: do zeskanowania z ekranu albo jako naklejka.
Future<void> showProtocolQr(BuildContext context, AppData app, Protocol p) {
  final date = formatDay(p.createdAt);
  Future<void> sticker() async {
    final bytes = await buildProtocolSticker(
      protocol: p,
      date: date,
      company: app.settings.get('company'),
      phone: app.settings.get('phone'),
      regular: await rootBundle.load('assets/fonts/DejaVuSans.ttf'),
      bold: await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'),
    );
    if (!context.mounted) return;
    await showPdf(context, 'naklejka-${p.id.substring(0, 4)}.pdf', bytes);
  }

  return showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(p.number.isEmpty ? 'Kod protokołu' : 'Protokół ${p.number}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrCode(protocolCode(p, date: date), size: 220),
            const SizedBox(height: 8),
            const Text(
              'Zeskanuj w „Protokołach” na drugim urządzeniu.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Zamknij'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: mainButton(dialog, 'Naklejka PDF', sticker)),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
