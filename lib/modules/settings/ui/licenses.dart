import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/version.dart';

bool _fontAdded = false;

/// Licencja programu i bibliotek. Biblioteki dokłada sam Flutter, czcionkę
/// trzeba dopisać ręcznie.
void showLicenses(BuildContext context) {
  if (!_fontAdded) {
    _fontAdded = true;
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(const [
        'DejaVu (czcionka)',
      ], await rootBundle.loadString('assets/fonts/LICENSE-DejaVu.txt'));
    });
  }
  showLicensePage(
    context: context,
    applicationName: 'Obwód',
    applicationVersion: appVersion,
    applicationLegalese:
        '© 2026–2027 kostek415contact-hash. Wszelkie prawa zastrzeżone.',
  );
}
