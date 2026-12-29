import 'dart:async';

import 'package:flutter/material.dart';

import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/sync/data/api.dart';

const _path = '/api/collections/editing/records';

/// Zgłasza serwerowi, że dokument jest otwarty, i sprawdza, kto jeszcze go ma.
/// To ostrzeżenie, nie blokada.
class EditPresence extends ChangeNotifier {
  EditPresence(
    this.app,
    this.kind,
    this.rid, {
    this.every = const Duration(seconds: 15),
  });
  final AppData app;
  final String kind, rid;
  final Duration every;

  List<String> others = [];
  bool offline = false, unsupported = false;
  bool get enabled => app.sync.server.isNotEmpty;

  Timer? _timer;
  String? _id;
  int _beat = 0;
  bool _busy = false, _closed = false;

  void start() {
    if (!enabled) return;
    unawaited(beat());
    _timer = Timer.periodic(every, (_) => unawaited(beat()));
  }

  Future<Map<String, dynamic>> _register(Api api) async {
    final user = app.sync.userId;
    try {
      return await api.call(
        'POST',
        _path,
        body: {
          'kind': kind,
          'rid': rid,
          'device': app.sync.device,
          'user': user,
          'name': app.sync.email,
          'beat': 0,
        },
      );
    } on ApiException catch (e) {
      if (e.status != 400) rethrow;
      // został wpis z poprzedniego otwarcia
      final r = await api.call(
        'GET',
        _path,
        query: {
          'filter':
              'kind="$kind" && rid="$rid" && device="${app.sync.device}" && user="$user"',
        },
      );
      final old = (r['items'] as List).first as Map<String, dynamic>;
      return api.call(
        'PATCH',
        '$_path/${old['id']}',
        body: {'beat': (old['beat'] as num) + 1},
      );
    }
  }

  Future<void> beat() async {
    if (_busy || _closed || !enabled) return;
    if (!app.sync.loggedIn) return _show([], offline: true);
    if (app.sync.role == 'viewer') return;
    _busy = true;
    final api = app.sync.api;
    try {
      final mine = _id == null
          ? await _register(api)
          : await api.call('PATCH', '$_path/$_id', body: {'beat': ++_beat});
      _id = mine['id'] as String;
      if (_closed) return await _remove();
      final r = await api.call(
        'GET',
        _path,
        query: {'filter': 'kind="$kind" && rid="$rid"'},
      );
      // czas z serwera: zegary urządzeń mogą się różnić
      final now = DateTime.parse(mine['updated'] as String);
      _show([
        for (final e in (r['items'] as List).cast<Map<String, dynamic>>())
          if (e['id'] != _id &&
              now.difference(DateTime.parse(e['updated'] as String)).abs() <
                  const Duration(seconds: 45))
            e['name'] as String,
      ]);
    } on ApiException catch (e) {
      if (e.status == 404) {
        // nie ma wpisu albo serwer nie zna jeszcze tej kolekcji
        unsupported = _id == null;
        _id = null;
        _show([]);
      }
    } catch (_) {
      _show([], offline: true);
    } finally {
      _busy = false;
    }
  }

  void _show(List<String> names, {bool offline = false}) {
    if (_closed) return;
    others = names;
    this.offline = offline;
    notifyListeners();
  }

  Future<void> _remove() async {
    final id = _id;
    _id = null;
    if (id == null) return;
    try {
      await app.sync.api.call('DELETE', '$_path/$id');
    } catch (_) {
      // bez połączenia wpis sam się przedawni
    }
  }

  /// Wywoływane przy zamknięciu edytora.
  Future<void> stop() async {
    _closed = true;
    _timer?.cancel();
    if (!_busy) await _remove();
  }
}

/// Ostrzeżenie nad treścią edytora.
class EditArea extends StatelessWidget {
  const EditArea(this.presence, this.child, {super.key});
  final EditPresence presence;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      EditBanner(presence),
      Expanded(child: child),
    ],
  );
}

class EditBanner extends StatelessWidget {
  const EditBanner(this.presence, {super.key});
  final EditPresence presence;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: presence,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final (IconData, Color, String)? b = !presence.enabled
          ? null
          : presence.offline
          ? (
              Icons.cloud_off,
              colors.tertiaryContainer,
              'Brak połączenia z serwerem: pracujesz na lokalnej kopii. '
                  'Nie widać, czy ktoś inny edytuje ten dokument.',
            )
          : presence.others.isNotEmpty
          ? (
              Icons.warning_amber,
              colors.errorContainer,
              'Ten dokument edytuje teraz: ${presence.others.join(', ')}. '
                  'Zmiany w tym samym polu mogą zostać odłożone.',
            )
          : presence.unsupported
          ? (
              Icons.info_outline,
              colors.surfaceContainerHighest,
              'Zaktualizuj serwer (obwod-update), aby widzieć, kto edytuje.',
            )
          : null;
      if (b == null) return const SizedBox.shrink();
      return Material(
        color: b.$2,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Icon(b.$1),
              const SizedBox(width: 10),
              Expanded(child: Text(b.$3)),
            ],
          ),
        ),
      );
    },
  );
}
