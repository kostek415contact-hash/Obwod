import 'package:obwod/app/app_data.dart';
import 'package:obwod/modules/server/data/proxmox.dart';

const _keys = ['url', 'node', 'vmid', 'token', 'print'];

/// Token zostaje do zamknięcia programu, gdy nie ma magazynu kluczy.
final _session = <String, String>{};

String _secretKey(AppData app) => 'pve:${app.directory}';

/// Zapisany dostęp do Proxmoxa albo null.
PveConfig? loadPve(AppData app) {
  final values = [for (final k in _keys) app.settings.get('pve.$k')];
  final stored = app.sync.secrets.read(_secretKey(app));
  final secret = stored.isNotEmpty ? stored : _session[_secretKey(app)] ?? '';
  if (values.first.isEmpty || secret.isEmpty) return null;
  return PveConfig(
    url: values[0],
    node: values[1],
    vmid: int.tryParse(values[2]) ?? 0,
    tokenId: values[3],
    secret: secret,
    fingerprint: values[4],
  );
}

/// Sekret tylko w magazynie kluczy, nigdy w bazie.
Future<void> savePve(AppData app, PveConfig? c) async {
  final values = c == null
      ? List.filled(_keys.length, '')
      : [c.url, c.node, '${c.vmid}', c.tokenId, c.fingerprint];
  for (var i = 0; i < _keys.length; i++) {
    app.settings.set('pve.${_keys[i]}', values[i]);
  }
  final key = _secretKey(app);
  _session[key] = c?.secret ?? '';
  await app.sync.secrets.write(key, c?.secret ?? '');
}
