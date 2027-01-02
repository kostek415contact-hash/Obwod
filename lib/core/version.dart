/// Zgodna z pubspec.yaml (pilnuje tego test/version_test.dart).
const _version = '1.5.2';

/// Numer kompilacji na GitHubie. Ma go tylko wersja testowa (gałąź `test`).
const _build = String.fromEnvironment('BUILD');

/// „Obwód TEST”: instaluje się obok głównego, ma własne dane i aktualizacje.
const isTestChannel = _build != '';

const appVersion = isTestChannel ? '$_version.$_build' : _version;
const baseVersion = _version;

const appName = isTestChannel ? 'Obwód TEST' : 'Obwód';

/// Katalog na dokumenty i kopie, osobny dla wersji testowej.
const appFolder = isTestChannel ? 'Obwod-test' : 'Obwod';

const repository = 'kostek415contact-hash/Obwod';
