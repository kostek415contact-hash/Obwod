/// Krotność prądu znamionowego dająca zadziałanie wyzwalacza zwarciowego.
const tripFactors = {'B': 5, 'C': 10, 'D': 20};

/// Prądy wyłączające wkładek gG [A] w czasie 0,4 s i 5 s, z literatury (za
/// E. Musiałem, Politechnika Gdańska). Charakterystyki producentów mogą się
/// różnić, więc dla konkretnej wkładki można dodać własne zabezpieczenie.
const _gg = <int, (int, int)>{
  4: (32, 19),
  6: (50, 28),
  10: (80, 48),
  16: (120, 70),
  20: (150, 86),
  25: (210, 115),
  32: (250, 150),
  40: (300, 200),
  50: (460, 250),
  63: (610, 330),
};

/// Rodzaje do wyboru; „gG” to czas 0,4 s, „inne” to Ia wpisany ręcznie.
const protectionTypes = {
  'B': 'B',
  'C': 'C',
  'D': 'D',
  'gG': 'gG 0,4 s',
  'gG 5s': 'gG 5 s',
  'inne': 'inne',
};

bool isFuse(String type) => type == 'gG' || type == 'gG 5s';

/// Czy wpisuje się prąd znamionowy (a nie od razu wyłączający).
bool hasRatedCurrent(String type) =>
    tripFactors.containsKey(type) || isFuse(type);

/// Prąd wyłączający wkładki; null dla prądu spoza tablicy.
double? fuseCurrent(String type, double? amps) {
  if (amps == null || amps != amps.roundToDouble()) return null;
  final row = _gg[amps.toInt()];
  if (row == null) return null;
  return (type == 'gG' ? row.$1 : row.$2).toDouble();
}

List<String> get fuseRatings => [for (final a in _gg.keys) '$a'];

/// Krótki zapis, np. „B16”, „gG 25 A (5 s)” albo własna nazwa.
String protectionLabel(String type, String current) => switch (type) {
  'gG' => 'gG $current A',
  'gG 5s' => 'gG $current A (5 s)',
  _ when tripFactors.containsKey(type) || type == 'inne' => '$type$current',
  _ => type,
};
