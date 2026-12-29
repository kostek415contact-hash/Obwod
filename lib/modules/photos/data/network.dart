import 'dart:io';

import 'package:flutter/services.dart';

/// Czy teraz jest płatny internet (dane komórkowe). Poza Androidem nie.
Future<bool> onMeteredNetwork() async {
  if (!Platform.isAndroid) return false;
  try {
    return await const MethodChannel('obwod/przypomnienia')
            .invokeMethod<bool>('metered') ??
        false;
  } on Exception {
    return false;
  }
}
