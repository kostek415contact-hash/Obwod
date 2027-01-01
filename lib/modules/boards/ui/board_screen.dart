import 'dart:io';

import 'package:flutter/material.dart';
import 'package:obwod/core/ui/basics.dart';
import 'package:obwod/modules/boards/ui/board_scan_screen.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/modules/protocols/ui/new_protocol.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'package:obwod/app/app_data.dart';
import 'package:obwod/core/util/files.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';
import 'package:obwod/modules/sync/data/presence.dart';
import 'package:obwod/modules/boards/data/boards.dart';
import 'package:obwod/modules/boards/ui/device_editor.dart';
import 'package:obwod/modules/boards/pdf/label_pdf.dart';
import 'package:obwod/modules/photos/ui/add_photos.dart';
import 'package:obwod/modules/photos/ui/photo_thumbnail.dart';

part 'board_rows.dart';

/// Pyta o nazwę; dwie rozdzielnice klienta nie mogą się nazywać tak samo.
Future<String?> askBoardName(
  BuildContext context,
  AppData app,
  String clientId, {
  Board? board,
}) async {
  final taken = {
    for (final b in app.boards.ofClient(clientId))
      if (b.id != board?.id) b.name.toLowerCase(),
  };
  var proposed = 'RG';
  for (var i = 2; taken.contains(proposed.toLowerCase()); i++) {
    proposed = 'RG $i';
  }
  final v = await askFields(
    context,
    'Rozdzielnica',
    {'Nazwa, np. RG albo Piętro': board?.name ?? proposed},
    validate: (v) => v[0].isEmpty
        ? 'Podaj nazwę.'
        : taken.contains(v[0].toLowerCase())
        ? 'Ten klient ma już rozdzielnicę o tej nazwie.'
        : null,
  );
  return v?[0];
}

/// Rzędy aparatów jednej rozdzielnicy. Każda zmiana zapisuje się od razu.
class BoardScreen extends StatefulWidget {
  const BoardScreen(this.app, this.client, this.board, {super.key});
  final AppData app;
  final Client client;
  final Board board;
  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> {
  Board get board => widget.board;
  late final presence = EditPresence(widget.app, 'board', board.id);

  @override
  void initState() {
    super.initState();
    presence.start();
  }

  @override
  void dispose() {
    presence.stop();
    super.dispose();
  }

  void change(VoidCallback f) {
    if (!widget.app.access.edits('board')) return;
    setState(f);
    widget.app.boards.save(board);
  }

  Future<void> edit(Device device, {bool isNew = false}) async {
    final result = await Navigator.push<(Device, bool)>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            DeviceEditor(board, device, isNew: isNew, presence: presence),
      ),
    );
    if (result == null || !mounted) return;
    change(() => board.put(result.$1));
    if (result.$2) await edit(board.next(result.$1.row), isNew: true);
  }

  Future<void> scan() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => BoardScanScreen(board, onChange: change),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> rename() async {
    final name = await askBoardName(
      context,
      widget.app,
      board.clientId,
      board: board,
    );
    if (name == null || !mounted) return;
    // zdjęcia są przypięte po nazwie
    for (final ph in widget.app.photos.ofClient(board.clientId)) {
      if (ph.room == board.name) widget.app.photos.save(ph..room = name);
    }
    change(() => board.name = name);
  }

  Future<void> remove() async {
    if (!await confirm(context, 'Usunąć rozdzielnicę ${board.name}?') ||
        !mounted) {
      return;
    }
    widget.app.boards.delete(board.id);
    Navigator.pop(context);
  }

  Future<void> photo() async {
    await addPhotos(
      context,
      widget.app,
      board.clientId,
      board.name,
      camera: Platform.isAndroid,
    );
    if (mounted) setState(() {});
  }

  /// RCD bez obwodów albo bez prądu różnicowego zniknęłaby z protokołu.
  Future<bool> checkRcds() async {
    final marks = board.labels;
    final behind = board.behindLone;
    if (behind.isNotEmpty) {
      final names = {for (final r in behind.values) marks[r.id]}.join(', ');
      final link = await confirm(
        context,
        '$names: brak przypisanych obwodów, więc nie trafi do pomiarów. '
        'Przypisać wyłączniki stojące za różnicówką (${behind.length})?',
      );
      if (!mounted) return false;
      if (link) {
        change(() {
          for (final e in behind.entries) {
            e.key.rcdId = e.value.id;
          }
        });
      }
    }
    final blank = [
      for (final d in board.ordered)
        if (d.hasRcd && d.rcdMa == null) marks[d.id],
    ];
    if (blank.isEmpty) return true;
    return confirm(
      context,
      '${blank.join(', ')}: brak prądu różnicowego, więc badanie RCD nie '
      'pojawi się w protokole. Utworzyć protokół mimo to?',
    );
  }

  Future<void> protocol() async {
    if (!await checkRcds() || !mounted) return;
    final p = await startProtocol(
      context,
      widget.app,
      clientId: board.clientId,
      place: widget.client.fullAddress,
      board: board.circuits({}),
      boardName: board.name,
    );
    if (p == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ProtocolEditor(widget.app, p)),
    );
  }

  Future<void> label(String format) async {
    final setting = widget.app.settings.get;
    final d = DateTime.now();
    final bytes = await buildLabelPdf(
      board: board,
      format: labelFormats[format]!,
      company: [
        setting('company'),
        if (setting('phone').isNotEmpty) 'tel. ${setting('phone')}',
      ].where((s) => s.isNotEmpty).join(', '),
      date:
          '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}',
      regular: await rootBundle.load('assets/fonts/DejaVuSans.ttf'),
      bold: await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'),
    );
    if (!mounted) return;
    await deliverFile(
      context,
      'naklejka-$format-${board.id.substring(0, 4)}.pdf',
      bytes,
      'application/pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    final marks = board.labels;
    final photos = widget.app.photos
        .ofClient(board.clientId)
        .where((ph) => ph.room == board.name)
        .toList();
    final header = <Widget>[
      Text(widget.client.title),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final ph in photos)
            PhotoThumbnail(
              widget.app,
              ph,
              onClosed: () {
                if (mounted) setState(() {});
              },
            ),
          OutlinedButton.icon(
            onPressed: photo,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: const Text('Zdjęcie'),
          ),
        ],
      ),
    ];
    final buttons = <Widget>[
      if (Platform.isAndroid && widget.app.access.edits('board')) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: scan,
          icon: const Icon(Icons.document_scanner_outlined),
          label: const Text('Skanuj aparaty kamerą'),
        ),
      ],
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isWide(context) ? 'Rozdzielnica ${board.name}' : board.name,
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.print_outlined),
            tooltip: 'Naklejka na drzwiczki',
            onSelected: label,
            itemBuilder: (_) => [
              for (final name in labelFormats.keys)
                PopupMenuItem(value: name, child: Text('Naklejka $name')),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Zmień nazwę',
            onPressed: rename,
          ),
          if (widget.app.access.deletes('board'))
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Usuń rozdzielnicę',
              onPressed: remove,
            ),
        ],
      ),
      bottomNavigationBar: ActionBar([
        BarAction('Dodaj rząd', () => change(() => board.rows++)),
        BarAction(
          'Nowy protokół z tymi obwodami',
          board.devices.any((d) => d.isCircuit) ? protocol : null,
          accent: true,
        ),
      ]),
      body: EditArea(
        presence,
        isWide(context)
            ? Columns(
                [
                  [...header, const SizedBox(height: 12), ...buttons],
                  [for (var r = 0; r < board.rows; r++) rail(r, marks)],
                ],
                flex: const [1, 4],
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      ...header,
                      const SizedBox(height: 12),
                      for (var r = 0; r < board.rows; r++) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
                          child: Text(
                            'Rząd ${r + 1}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        ...tree(r, marks),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () => edit(board.next(r), isNew: true),
                              icon: const Icon(Icons.add),
                              label: const Text('Dodaj aparat'),
                            ),
                            const Spacer(),
                            if (r > 0 &&
                                r == board.rows - 1 &&
                                board.row(r).isEmpty)
                              TextButton(
                                onPressed: () => change(() => board.rows--),
                                child: const Text('Usuń pusty rząd'),
                              ),
                          ],
                        ),
                      ],
                      ...buttons,
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
