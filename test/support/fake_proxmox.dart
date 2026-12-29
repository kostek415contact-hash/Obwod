import 'dart:convert';
import 'dart:io';

import 'package:obwod/modules/server/data/proxmox.dart';

/// Udawany Proxmox z jednym kontenerem, na zwykłym HTTP na tym komputerze.
class FakeProxmox {
  FakeProxmox._(this._server) {
    _server.listen(_handle);
  }
  final HttpServer _server;

  static Future<FakeProxmox> start() async =>
      FakeProxmox._(await HttpServer.bind('127.0.0.1', 0));

  Future<void> stop() => _server.close(force: true);

  String get url => 'http://127.0.0.1:${_server.port}';
  PveConfig get config =>
      PveConfig.parse('obwod-pve|$url|pve|105|obwod@pve!obwod105|tajne-123|');

  bool running = true;
  int cores = 1, memory = 512;
  String rolledBack = '';
  String taskResult = 'OK';
  final snapshots = <Map<String, Object>>[
    {'name': 'stara', 'snaptime': 1700000000, 'description': 'Przed zmianą'},
  ];

  Future<void> _handle(HttpRequest r) async {
    final form = Uri.splitQueryString(await utf8.decodeStream(r));
    final response = r.response;
    final auth = r.headers.value('authorization');
    if (auth != 'PVEAPIToken=obwod@pve!obwod105=tajne-123') {
      response.statusCode = 401;
      await response.close();
      return;
    }
    final path = r.uri.path.replaceFirst('/api2/json/nodes/pve/', '');
    Object? data;
    const task = 'UPID:pve:0001:vz';
    switch ((r.method, path)) {
      case ('GET', 'lxc/105/status/current'):
        data = {
          'name': 'obwod',
          'status': running ? 'running' : 'stopped',
          'cpu': 0.03,
          'mem': 100 << 20,
          'maxmem': memory << 20,
          'disk': 1 << 30,
          'maxdisk': 8 << 30,
          'uptime': 60,
        };
      case ('GET', 'lxc/105/config'):
        data = {'cores': cores, 'memory': memory, 'onboot': 1};
      case ('PUT', 'lxc/105/config'):
        cores = int.parse(form['cores']!);
        memory = int.parse(form['memory']!);
      case ('POST', 'lxc/105/status/start'):
        running = true;
        data = task;
      case ('POST', 'lxc/105/status/shutdown'):
        running = false;
        data = task;
      case ('POST', 'lxc/105/status/reboot'):
        data = task;
      case ('GET', 'lxc/105/snapshot'):
        data = [
          ...snapshots,
          {'name': 'current', 'description': 'You are here!'},
        ];
      case ('POST', 'lxc/105/snapshot'):
        if (taskResult == 'OK') {
          snapshots.add({
            'name': form['snapname']!,
            'description': form['description']!,
            'snaptime': 1800000000,
          });
        }
        data = task;
      case ('POST', 'lxc/105/snapshot/stara/rollback'):
        rolledBack = 'stara';
        running = false;
        data = task;
      case ('DELETE', 'lxc/105/snapshot/stara'):
        snapshots.removeWhere((s) => s['name'] == 'stara');
        data = task;
      case ('GET', _) when path.startsWith('tasks/'):
        data = {'status': 'stopped', 'exitstatus': taskResult};
      default:
        response.statusCode = 501;
    }
    response.write(jsonEncode({'data': data}));
    await response.close();
  }
}
