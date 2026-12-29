import 'package:obwod/modules/sync/data/api.dart';

const _path = '/api/collections/devices/records';

/// Urządzenie, z którego ktoś się synchronizował.
class Device {
  Device.fromRecord(Map<String, dynamic> r)
    : id = r['id'] as String,
      user = r['user'] as String? ?? '',
      device = r['device'] as String? ?? '',
      name = r['name'] as String? ?? '',
      version = r['version'] as String? ?? '',
      seen = DateTime.tryParse(r['seen'] as String? ?? '')?.toLocal();
  final String id, user, device, name, version;
  final DateTime? seen;
}

class DeviceRepo {
  DeviceRepo(this.api);
  final Api api;

  /// Właściciel dostaje urządzenia wszystkich, inni tylko swoje.
  Future<List<Device>> all() async {
    final r = await api.call(
      'GET',
      _path,
      query: {'perPage': '200', 'sort': '-seen'},
    );
    return [
      for (final d in r['items'] as List)
        Device.fromRecord(d as Map<String, dynamic>),
    ];
  }

  Future<void> report({
    required String user,
    required String device,
    required String name,
    required String version,
  }) async {
    final found = await api.call(
      'GET',
      _path,
      query: {'perPage': '1', 'filter': 'user="$user" && device="$device"'},
    );
    final items = found['items'] as List;
    final body = {'name': name, 'version': version};
    if (items.isEmpty) {
      await api.call(
        'POST',
        _path,
        body: {'user': user, 'device': device, ...body},
      );
    } else {
      await api.call(
        'PATCH',
        '$_path/${(items.first as Map)['id']}',
        body: body,
      );
    }
  }

  /// Usuwa tylko wpis z listy; urządzenie wylogowuje zmiana hasła.
  Future<void> forget(Device d) => api.call('DELETE', '$_path/${d.id}');
}
