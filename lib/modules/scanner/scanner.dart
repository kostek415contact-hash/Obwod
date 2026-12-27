import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Skan aparatem tylko na telefonie. Na komputerze czytnik USB wpisuje kod
/// do pola jak klawiatura.
bool get canScan => Platform.isAndroid;

/// Zwraca odczytany kod albo null po zamknięciu.
Future<String?> scanCode(BuildContext context) => Navigator.push<String>(
  context,
  MaterialPageRoute(builder: (_) => const _ScanPage()),
);

class _ScanPage extends StatefulWidget {
  const _ScanPage();
  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> {
  final controller = MobileScannerController();
  bool done = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Skanuj kod'),
      actions: [
        IconButton(
          icon: const Icon(Icons.flashlight_on_outlined),
          tooltip: 'Latarka',
          onPressed: () async {
            try {
              await controller.toggleTorch();
            } on MobileScannerException {
              // aparat jeszcze nie ruszył
            }
          },
        ),
      ],
    ),
    body: MobileScanner(
      controller: controller,
      errorBuilder: (_, error) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aparat jest niedostępny. Zezwól programowi na aparat '
            'w ustawieniach telefonu.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
      onDetect: (capture) {
        final code = capture.barcodes.firstOrNull?.rawValue;
        if (done || code == null || code.isEmpty) return;
        done = true;
        Navigator.pop(context, code);
      },
    ),
  );
}
