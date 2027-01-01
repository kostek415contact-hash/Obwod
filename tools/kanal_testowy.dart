// Wywoływane przez GitHub Actions na gałęzi `test`, przed budowaniem:
//   dart run tools/kanal_testowy.dart
// Zmienia nazwę, identyfikator i ikonę, żeby „Obwód TEST” instalował się obok
// głównego i miał własne dane. Zmian nie wolno wysyłać do repozytorium.
import 'dart:convert';
import 'dart:io';

/// Plik → (co jest, co ma być). Brak któregokolwiek napisu przerywa budowanie:
/// inaczej wersja testowa mogłaby po cichu nadpisać główną.
const replacements = <String, List<(String, String)>>{
  'android/app/build.gradle.kts': [
    (
      'applicationId = "pl.obwod.obwod"',
      'applicationId = "pl.obwod.obwod.test"',
    ),
  ],
  'android/app/src/main/AndroidManifest.xml': [
    ('android:label="Obwód"', 'android:label="Obwód TEST"'),
  ],
  'linux/CMakeLists.txt': [
    (
      'set(APPLICATION_ID "pl.obwod.obwod")',
      'set(APPLICATION_ID "pl.obwod.obwod.test")',
    ),
  ],
  'linux/runner/my_application.cc': [('"Obwód"', '"Obwód TEST"')],
  'windows/runner/main.cpp': [(r'L"Obw\u00f3d"', r'L"Obw\u00f3d TEST"')],
  // nazwa produktu wyznacza katalog z danymi na Windowsie
  'windows/runner/Runner.rc': [
    (r'"ProductName", "obwod"', r'"ProductName", "obwod-test"'),
  ],
  'tools/install.sh': [
    ('.local/opt/obwod"', '.local/opt/obwod-test"'),
    ('pl.obwod.obwod.desktop', 'pl.obwod.obwod.test.desktop'),
    ('Name=Obwód', 'Name=Obwód TEST'),
    ('StartupWMClass=pl.obwod.obwod', 'StartupWMClass=pl.obwod.obwod.test'),
    ('w menu jako Obwód.', 'w menu jako Obwód TEST.'),
  ],
  'tools/windows.iss': [
    ('AppId=pl.obwod.obwod', 'AppId=pl.obwod.obwod.test'),
    ('AppName=Obwód', 'AppName=Obwód TEST'),
    (r'\Programs\Obwod', r'\Programs\Obwod-test'),
    ('OutputBaseFilename=obwod-', 'OutputBaseFilename=obwod-test-'),
    (r'{autoprograms}\Obwód', r'{autoprograms}\Obwód TEST'),
    (r'{autodesktop}\Obwód', r'{autodesktop}\Obwód TEST'),
    ('Uruchom Obwód', 'Uruchom Obwód TEST'),
  ],
};

/// Pomarańczowe ikony zamiast niebieskich.
const icons = <String, String>{
  'obwod.svg': 'assets/icon/obwod.svg',
  'obwod.png': 'assets/icon/obwod.png',
  'app_icon.ico': 'windows/runner/resources/app_icon.ico',
  'mdpi.png': 'android/app/src/main/res/mipmap-mdpi/ic_launcher.png',
  'hdpi.png': 'android/app/src/main/res/mipmap-hdpi/ic_launcher.png',
  'xhdpi.png': 'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png',
  'xxhdpi.png': 'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png',
  'xxxhdpi.png': 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
};

void applyTestChannel(Directory root) {
  File at(String path) => File.fromUri(root.uri.resolve(path));
  for (final MapEntry(key: path, value: changes) in replacements.entries) {
    final file = at(path);
    final bytes = file.readAsBytesSync();
    // instalator Windows potrzebuje znacznika BOM, który utf8.decode usuwa
    final bom =
        bytes.length > 2 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF;
    var text = utf8.decode(bytes);
    for (final (from, to) in changes) {
      if (!text.contains(from)) {
        throw StateError('$path: nie ma „$from”');
      }
      text = text.replaceAll(from, to);
    }
    file.writeAsBytesSync([
      if (bom) ...const [0xEF, 0xBB, 0xBF],
      ...utf8.encode(text),
    ]);
  }
  for (final MapEntry(key: name, value: target) in icons.entries) {
    at('tools/ikona-test/$name').copySync(at(target).path);
  }
}

void main() => applyTestChannel(Directory.current);
