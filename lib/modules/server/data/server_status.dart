import 'package:obwod/modules/sync/data/api.dart';

const _path = '/api/collections/server_status/records';
const _id = 'obwodserwer0001';

/// Stan zapisany przez skrypt kopii na serwerze.
typedef ServerStatus = ({
  int dataBytes,
  int filesBytes,
  String version,
  String backup,
  String second,
  String restore,
  String updated,
  bool requested,
});

/// Null: serwer nie ma jeszcze tej tabeli albo konto nie jest właścicielem.
Future<ServerStatus?> serverStatus(Api api) async {
  try {
    final r = await api.call('GET', _path);
    final items = r['items'] as List;
    if (items.isEmpty) return null;
    final m = items.first as Map<String, dynamic>;
    String text(String k) => m[k] as String? ?? '';
    int number(String k) => (m[k] as num? ?? 0).toInt();
    return (
      dataBytes: number('data_bytes'),
      filesBytes: number('files_bytes'),
      version: text('version'),
      backup: text('backup'),
      second: text('second'),
      restore: text('restore'),
      updated: text('updated'),
      requested: m['requested'] == true,
    );
  } on ApiException catch (e) {
    if (e.status == 404 || e.status == 403) return null;
    rethrow;
  }
}

/// Serwer zrobi kopię w ciągu minuty.
Future<void> askForBackup(Api api) =>
    api.call('PATCH', '$_path/$_id', body: {'requested': true});

String bytesWords(int bytes) {
  if (bytes >= 1 << 30) {
    return '${(bytes / (1 << 30)).toStringAsFixed(1).replaceAll('.', ',')} GB';
  }
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).round()} MB';
  return '${(bytes / 1024).round()} kB';
}
