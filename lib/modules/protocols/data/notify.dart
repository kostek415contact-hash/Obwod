import 'dart:io';

import 'package:flutter/services.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/protocols/data/reminders.dart';

const _channel = MethodChannel('obwod/przypomnienia');

typedef Notice = ({int at, String title, String text});

/// Powiadomienia do ustawienia: 14 dni przed terminem i w dniu terminu o 9:00.
/// Najbliższe 50; tych z przeszłości już nie ma.
List<Notice> notices(AppData app, {DateTime? now}) {
  final from = now ?? DateTime.now();
  final result = <Notice>[];
  for (final r in reminders(app.protocols.peek(), today: from, ahead: 3650)) {
    for (final before in [14, 0]) {
      final at = DateTime(r.due.year, r.due.month, r.due.day - before, 9);
      if (!at.isAfter(from)) continue;
      final p = r.protocol;
      result.add((
        at: at.millisecondsSinceEpoch,
        title: before == 0 ? 'Dzisiaj termin przeglądu' : 'Przegląd za 14 dni',
        text: [p.title, p.place].where((s) => s.isNotEmpty).join(', '),
      ));
    }
  }
  result.sort((a, b) => a.at - b.at);
  return result.take(50).toList();
}

/// Zastępuje wcześniej ustawione powiadomienia (tylko Android). Wyłączone
/// w ustawieniach oznacza pustą listę.
Future<void> scheduleReminders(AppData app, {bool ask = false}) async {
  if (!Platform.isAndroid) return;
  final on = app.settings.get('notify.due') == '1';
  try {
    await _channel.invokeMethod<void>('schedule', {
      'ask': ask,
      'items': [
        if (on)
          for (final n in notices(app))
            {'at': n.at, 'title': n.title, 'text': n.text},
      ],
    });
  } on PlatformException {
    // brak powiadomień nie może zatrzymać programu
  } on MissingPluginException {
    // jw.
  }
}
