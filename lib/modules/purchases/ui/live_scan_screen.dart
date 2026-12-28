import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'package:obwod/core/util/money.dart';
import 'package:obwod/modules/purchases/data/live_reading.dart';
import 'package:obwod/modules/purchases/data/ocr.dart';
import 'package:obwod/modules/purchases/data/receipt_parser.dart';

/// Odczytane pozycje i jedno zdjęcie do porównania.
typedef LiveResult = ({Receipt receipt, String? photo});

/// Skanowanie paragonu z podglądu kamery; obraz nie opuszcza telefonu.
class LiveScanScreen extends StatefulWidget {
  const LiveScanScreen({super.key});
  @override
  State<LiveScanScreen> createState() => _LiveScanScreenState();
}

class _LiveScanScreenState extends State<LiveScanScreen> {
  final reading = LiveReading();
  final recognizer = TextRecognizer();
  CameraController? camera;
  String? error;
  bool busy = false, finishing = false, torch = false;
  Future<void> current = Future.value();
  DateTime last = DateTime(0);

  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    try {
      final all = await availableCameras();
      final back = all.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => all.first,
      );
      final c = CameraController(
        back,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );
      await c.initialize();
      if (!mounted) return await c.dispose();
      camera = c;
      await c.startImageStream(frame);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => error = 'Nie udało się włączyć aparatu: $e');
    }
  }

  /// Bierze klatkę tylko, gdy poprzednia jest już przeczytana.
  void frame(CameraImage image) {
    if (busy || finishing) return;
    if (DateTime.now().difference(last).inMilliseconds < 250) return;
    busy = true;
    current = read(image).whenComplete(() {
      busy = false;
      last = DateTime.now();
    });
  }

  Future<void> read(CameraImage image) async {
    final c = camera;
    if (c == null) return;
    try {
      final turned = switch (c.value.deviceOrientation) {
        DeviceOrientation.portraitUp => 0,
        DeviceOrientation.landscapeLeft => 90,
        DeviceOrientation.portraitDown => 180,
        DeviceOrientation.landscapeRight => 270,
      };
      final rotation = InputImageRotationValue.fromRawValue(
        (c.description.sensorOrientation - turned + 360) % 360,
      );
      if (rotation == null) return;
      final plane = image.planes.first;
      final result = await recognizer.processImage(
        InputImage.fromBytes(
          bytes: plane.bytes,
          metadata: InputImageMetadata(
            size: Size(image.width.toDouble(), image.height.toDouble()),
            rotation: rotation,
            format: InputImageFormat.nv21,
            bytesPerRow: plane.bytesPerRow,
          ),
        ),
      );
      if (!mounted || finishing) return;
      final before = reading.complete;
      setState(() => reading.add(parseReceipt(textRows(result))));
      if (!before && reading.complete) HapticFeedback.mediumImpact();
    } catch (e) {
      if (mounted) setState(() => error = 'Błąd odczytu: $e');
    }
  }

  Future<void> finish() async {
    setState(() => finishing = true);
    String? photo;
    try {
      await current;
      await camera?.stopImageStream();
      photo = (await camera?.takePicture())?.path;
    } catch (_) {
      // zdjęcie jest tylko do podglądu, pozycje już są
    }
    if (mounted) {
      Navigator.pop<LiveResult>(context, (
        receipt: reading.receipt,
        photo: photo,
      ));
    }
  }

  @override
  void dispose() {
    camera?.dispose();
    // nie zamykamy rozpoznawania w środku czytania klatki
    current.whenComplete(recognizer.close);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = camera;
    final colors = Theme.of(context).colorScheme;
    final lines = reading.lines;
    final total = reading.total;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Skanowanie'),
        actions: [
          if (c != null)
            IconButton(
              tooltip: 'Latarka',
              icon: Icon(torch ? Icons.flash_on : Icons.flash_off),
              onPressed: () async {
                torch = !torch;
                await c.setFlashMode(torch ? FlashMode.torch : FlashMode.off);
                if (mounted) setState(() {});
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              flex: 3,
              child: c == null
                  ? Center(
                      child: error == null
                          ? const CircularProgressIndicator()
                          : Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(error!),
                            ),
                    )
                  : Center(child: CameraPreview(c)),
            ),
            Container(
              width: double.infinity,
              color: reading.complete ? Colors.green.shade800 : null,
              padding: const EdgeInsets.all(10),
              child: Text(
                reading.complete
                    ? 'Komplet: suma zgadza się z paragonem '
                          '(${formatMoney(total!)})'
                    : lines.isEmpty
                    ? 'Trzymaj telefon blisko i przesuwaj powoli od góry'
                    : 'Pozycji: ${lines.length}, razem '
                          '${formatMoney(reading.receipt.sum)}'
                          '${total == null ? '' : ' z ${formatMoney(total)}'}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: reading.complete ? Colors.white : null,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: ListView(
                // nowe pozycje są na dole, więc lista trzyma się końca
                reverse: true,
                children: [
                  for (final l in lines.reversed)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        l.sure ? Icons.check_circle : Icons.pending,
                        color: l.sure ? Colors.green : colors.outline,
                      ),
                      title: Text(l.best.name),
                      trailing: Text(
                        formatMoney(l.best.total ?? l.best.computed),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: lines.isEmpty || finishing ? null : finish,
                  child: const Text('Gotowe'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
