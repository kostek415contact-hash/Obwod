import 'dart:isolate';
import 'dart:typed_data';

/// Zgłasza postęp od 0 do 1.
typedef Report = void Function(double);

/// Praca nad dokumentem, która może iść w osobnym wątku.
typedef PdfJob = Future<Uint8List> Function(Report report);

/// Ustawienia, z których korzystają dokumenty (dane firmy).
const documentSettings = [
  'address',
  'bank',
  'company',
  'email',
  'footer',
  'nip',
  'phone',
  'vat_basis',
];

/// Wykonuje [job] w osobnym wątku, żeby okno nie stawało, i przekazuje
/// jego postęp do [onProgress]. [job] może trzymać tylko zwykłe dane.
Future<Uint8List> inBackground(PdfJob job, Report onProgress) async {
  final port = ReceivePort()..listen((v) => onProgress(v as double));
  try {
    return await _run(job, port.sendPort);
  } finally {
    port.close();
  }
}

// Osobna funkcja: do wątku trafia tylko to, co tu widać.
Future<Uint8List> _run(PdfJob job, SendPort send) =>
    Isolate.run(() => job(send.send));
