import 'dart:io';

import 'package:obwod/modules/protocols/data/mpi520.dart';

/// Port miernika na Linuksie: `/dev/ttyACM*` z identyfikatorem USB 1834:0012.
String? findMpi520() {
  if (!Platform.isLinux) return null;
  String read(String path) {
    try {
      return File(path).readAsStringSync().trim();
    } on FileSystemException {
      return '';
    }
  }

  for (var i = 0; i < 16; i++) {
    final usb = '/sys/class/tty/ttyACM$i/device/..';
    if (read('$usb/idVendor') == '1834' && read('$usb/idProduct') == '0012') {
      return '/dev/ttyACM$i';
    }
  }
  return null;
}

class SerialLink implements MeterLink {
  SerialLink._(this._file);
  final RandomAccessFile _file;

  static Future<SerialLink> open(String path) async {
    // surowy tryb; odczyt wraca po pół sekundy ciszy
    final r = await Process.run('stty', [
      '-F',
      path,
      'raw',
      '-echo',
      'clocal',
      '-hupcl',
      'min',
      '0',
      'time',
      '5',
    ]);
    try {
      if (r.exitCode != 0) throw FileSystemException('${r.stderr}', path);
      return SerialLink._(await File(path).open(mode: FileMode.write));
    } on FileSystemException {
      throw FormatException(
        'Nie mogę otworzyć portu miernika ($path). Dodaj konto do grupy: '
        'sudo usermod -aG dialout \$USER, a potem wyloguj się i zaloguj. '
        'Port może też trzymać inny program.',
      );
    }
  }

  @override
  Future<void> write(List<int> bytes) => _file.writeFrom(bytes);

  @override
  Future<List<int>> read(int max) => _file.read(max);

  @override
  Future<void> close() => _file.close();
}
