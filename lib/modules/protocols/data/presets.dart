import 'dart:convert';

/// Własne zestawy: nazwa i opis do wstawienia, np. „Moja kuchnia”.
Map<String, String> readPresets(String stored) {
  try {
    final v = jsonDecode(stored);
    if (v is Map) {
      return {
        for (final e in v.entries)
          if (e.value is String) '${e.key}': e.value as String,
      };
    }
  } on FormatException {
    // puste albo uszkodzone: zaczynamy od nowa
  }
  return {};
}

String writePresets(Map<String, String> presets) => jsonEncode(presets);
