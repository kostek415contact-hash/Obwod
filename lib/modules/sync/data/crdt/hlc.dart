/// Zegar hybrydowy: czas w milisekundach, licznik i id urządzenia. Zapis ma
/// stałą szerokość, więc kolejność napisów to kolejność zdarzeń.
library;

/// Tyle zegar może się różnić, zanim program o tym ostrzeże.
const clockTolerance = Duration(minutes: 5);

class Hlc implements Comparable<Hlc> {
  const Hlc(this.time, this.counter, this.device);
  final int time, counter;
  final String device;

  static Hlc parse(String s) {
    final a = s.indexOf('-'), b = s.indexOf('-', a + 1);
    if (a < 0 || b < 0) throw const FormatException('hlc');
    return Hlc(
      int.parse(s.substring(0, a)),
      int.parse(s.substring(a + 1, b)),
      s.substring(b + 1),
    );
  }

  @override
  String toString() =>
      '${'$time'.padLeft(15, '0')}-${'$counter'.padLeft(6, '0')}-$device';

  @override
  int compareTo(Hlc other) => toString().compareTo(other.toString());
}

/// Zegar jednego urządzenia. Nigdy się nie cofa i wyprzedza wszystko, co
/// urządzenie już widziało, także gdy systemowy zegar jest źle ustawiony.
class HlcClock {
  HlcClock(this.device, {int Function()? wall, String last = ''})
    : _wall = wall ?? (() => DateTime.now().millisecondsSinceEpoch) {
    if (last.isNotEmpty) {
      final h = Hlc.parse(last);
      _time = h.time;
      _counter = h.counter;
    }
  }

  final String device;
  final int Function() _wall;
  int _time = 0, _counter = 0;

  /// Ostatni wydany lub przyjęty znacznik; do zapamiętania między startami.
  String get last => '${Hlc(_time, _counter, device)}';

  Hlc next() {
    final wall = _wall();
    if (wall > _time) {
      _time = wall;
      _counter = 0;
    } else if (_counter >= 999999) {
      _time++;
      _counter = 0;
    } else {
      _counter++;
    }
    return Hlc(_time, _counter, device);
  }

  /// Przyjmuje znacznik z innego urządzenia, żeby późniejsza tutaj zmiana
  /// była od niego nowsza.
  void see(String stamp) {
    final h = Hlc.parse(stamp);
    if (h.time > _time || (h.time == _time && h.counter > _counter)) {
      _time = h.time;
      _counter = h.counter;
    }
  }

  /// Ostrzeżenie o zegarze albo null. [serverTime] to czas z odpowiedzi
  /// serwera; bez niego widać tylko znaczniki z przyszłości.
  String? warning({DateTime? serverTime}) {
    final wall = _wall();
    if (serverTime != null) {
      final diff = wall - serverTime.millisecondsSinceEpoch;
      if (diff.abs() > clockTolerance.inMilliseconds) {
        final minutes = (diff.abs() / 60000).round();
        return 'Zegar tego urządzenia ${diff > 0 ? 'spieszy się' : 'spóźnia się'} '
            'o około $minutes min. Ustaw czas automatyczny.';
      }
    }
    if (_time - wall > clockTolerance.inMilliseconds) {
      return 'Są zmiany z datą z przyszłości. Sprawdź datę i godzinę na tym '
          'i pozostałych urządzeniach.';
    }
    return null;
  }
}
