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
  // od 0.74.0; na starszym serwerze zero i pusto
  bool actions,
  String action,
  DateTime? runningSince,
  int systemUpdates,
  String log,
  List<String> backups,
  List<String> history,
  int hour,
  int keepDaily,
  int keepWeekly,
  int keepMonthly,
  bool night,
  // od 0.75.0; dysk zero, gdy serwer ma starszy skrypt
  int diskUsed,
  int diskTotal,
  int backupSize,
  bool? autoFiles,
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
      actions: m.containsKey('action'),
      action: text('action'),
      runningSince: number('running_since') > 0
          ? DateTime.fromMillisecondsSinceEpoch(number('running_since') * 1000)
          : null,
      systemUpdates: number('system_updates'),
      log: text('log') == '-- No entries --' ? '' : text('log'),
      backups: lines(text('backups')),
      history: lines(text('history')).reversed.toList(),
      hour: number('hour'),
      keepDaily: number('keep_daily'),
      keepWeekly: number('keep_weekly'),
      keepMonthly: number('keep_monthly'),
      night: text('night') == '1',
      diskUsed: number('disk_used'),
      diskTotal: number('disk_total'),
      backupSize: number('backup_size'),
      autoFiles: switch (text('auto_files')) {
        '1' => true,
        '0' => false,
        _ => null,
      },
    );
  } on ApiException catch (e) {
    if (e.status == 404 || e.status == 403) return null;
    rethrow;
  }
}

List<String> lines(String text) => [
  for (final l in text.split('\n'))
    if (l.trim().isNotEmpty) l.trim(),
];

/// Czynność z zamkniętej listy w tools/serwer-kopie.sh; serwer zacznie ją w
/// ciągu minuty.
Future<void> askServer(Api api, String action, [String argument = '']) =>
    api.call(
      'PATCH',
      '$_path/$_id',
      body: {'requested': true, 'action': action, 'action_arg': argument},
    );

Future<void> saveBackupSettings(
  Api api, {
  required int hour,
  required int daily,
  required int weekly,
  required int monthly,
  required bool night,
}) => api.call(
  'PATCH',
  '$_path/$_id',
  body: {
    'hour': hour,
    'keep_daily': daily,
    'keep_weekly': weekly,
    'keep_monthly': monthly,
    'night': night ? '1' : '0',
  },
);

/// Przełącznik na serwerze: „night” albo „auto_files”.
Future<void> setServerSwitch(Api api, String field, bool on) =>
    api.call('PATCH', '$_path/$_id', body: {field: on ? '1' : '0'});

/// „29.12 02:30 · 21 MB”.
String lastBackupWords(ServerStatus s) =>
    s.backupSize == 0 ? s.backup : '${s.backup} · ${bytesWords(s.backupSize)}';

/// „glowna/dzienne/obwod-2026-12-29.tar.gz” po ludzku.
String backupWords(String name) {
  final m = RegExp(
    r'^(glowna|testowa)/(dzienne|tygodniowe|miesieczne|przed-wyczyszczeniem)/'
    r'obwod-(\d{4})-(\d\d)-(\d\d)',
  ).firstMatch(name);
  if (m == null) return name;
  final kind = switch (m[2]) {
    'dzienne' => 'dzienna',
    'tygodniowe' => 'tygodniowa',
    'przed-wyczyszczeniem' => 'sprzed czyszczenia',
    _ => 'miesięczna',
  };
  final test = m[1] == 'testowa' ? ' · dane testowe' : '';
  return '${m[5]}.${m[4]}.${m[3]} · $kind$test';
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
