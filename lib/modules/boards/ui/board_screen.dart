import 'dart:io';

import 'package:flutter/material.dart';
import 'package:obwod/core/ui/data_list.dart';
import 'package:obwod/modules/protocols/ui/new_protocol.dart';
import 'package:obwod/modules/protocols/ui/data_step.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'package:obwod/core/app.dart';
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

  Future<void> protocol() async {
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

  /// Jeden rząd jako drzewo: aparaty wcięte pod swoim RCD z tego rzędu.
  List<Widget> tree(int row, Map<String, String> marks) {
    final devices = board.row(row);
    final here = {for (final d in devices) d.id};
    final out = <Widget>[];
    final seen = <String>{};
    void add(Device d, int depth) {
      if (!seen.add(d.id)) return;
      final card = tile(d, marks[d.id]!, marks, nested: depth > 0);
      out.add(
        depth == 0
            ? card
            : Padding(
                padding: EdgeInsets.only(left: 20.0 * depth),
                child: Container(
                  padding: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        width: 2,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                  ),
                  child: card,
                ),
              ),
      );
      for (final c in devices.where((c) => c.rcdId == d.id)) {
        add(c, depth + 1);
      }
    }

    for (final d in devices) {
      if (!here.contains(d.rcdId)) add(d, 0);
    }
    return out;
  }

  Widget tile(
    Device d,
    String mark,
    Map<String, String> marks, {
    bool nested = false,
  }) {
    final behind = board.byId(d.rcdId);
    return Card(
      child: ListTile(
        onTap: () => edit(d),
        leading: Container(
          width: 48,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF17191C),
            borderRadius: BorderRadius.circular(8),
          ),
          child: FittedBox(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                mark,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
        title: Text(d.name.isEmpty ? deviceKinds[d.kind] ?? 'Aparat' : d.name),
        subtitle: Text(
          [
            d.spec,
            // RCD z innego rzędu nie widać po wcięciu
            if (!nested && behind != null) 'za ${marks[behind.id]}',
            d.product,
            if (d.pen) 'PEN',
            if (d.rcdOnPen) 'UWAGA: RCD przed PEN',
            if (d.note.isNotEmpty) d.note,
          ].where((s) => s.isNotEmpty).join(' · '),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'up') change(() => board.move(d, -1));
            if (v == 'down') change(() => board.move(d, 1));
            if (v == 'delete' &&
                await confirm(context, 'Usunąć $mark?') &&
                mounted) {
              change(() => board.remove(d));
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'up', child: Text('Przesuń w lewo (wyżej)')),
            PopupMenuItem(
              value: 'down',
              child: Text('Przesuń w prawo (niżej)'),
            ),
            PopupMenuItem(value: 'delete', child: Text('Usuń')),
          ],
        ),
      ),
    );
  }

  Future<void> menu(Device d, String mark, String v) async {
    if (v == 'up') change(() => board.move(d, -1));
    if (v == 'down') change(() => board.move(d, 1));
    if (v == 'delete' && await confirm(context, 'Usunąć $mark?') && mounted) {
      change(() => board.remove(d));
    }
  }

  Widget badge(String mark) => Container(
    width: 48,
    height: 44,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFF17191C),
      borderRadius: BorderRadius.circular(8),
    ),
    child: FittedBox(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          mark,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
  );

  List<PopupMenuEntry<String>> get actions => const [
    PopupMenuItem(value: 'up', child: Text('Przesuń w lewo (wyżej)')),
    PopupMenuItem(value: 'down', child: Text('Przesuń w prawo (niżej)')),
    PopupMenuItem(value: 'delete', child: Text('Usuń')),
  ];

  String details(Device d, Map<String, String> marks, bool nested) {
    final behind = board.byId(d.rcdId);
    return [
      d.spec,
      // RCD z innego rzędu nie widać po wcięciu
      if (!nested && behind != null) 'za ${marks[behind.id]}',
      d.product,
      if (d.pen) 'PEN',
      if (d.rcdOnPen) 'UWAGA: RCD przed PEN',
      if (d.note.isNotEmpty) d.note,
    ].where((s) => s.isNotEmpty).join(' · ');
  }

  /// Aparat jako moduł na szynie.
  Widget module(Device d, Map<String, String> marks, bool nested) => SizedBox(
    width: 160,
    height: 170,
    child: Card(
      child: InkWell(
        onTap: () => edit(d),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  badge(marks[d.id]!),
                  const Spacer(),
                  PopupMenuButton<String>(
                    onSelected: (v) => menu(d, marks[d.id]!, v),
                    itemBuilder: (_) => actions,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                d.name.isEmpty ? deviceKinds[d.kind] ?? 'Aparat' : d.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Expanded(
                child: Text(
                  details(d, marks, nested),
                  overflow: TextOverflow.fade,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Rząd jak na szynie; obwody za RCD stoją z nim w jednej ramce.
  Widget rail(int row, Map<String, String> marks) {
    final devices = board.row(row);
    final here = {for (final d in devices) d.id};
    final seen = <String>{};
    List<Widget> group(Device d, bool nested) => [
      if (seen.add(d.id)) ...[
        module(d, marks, nested),
        for (final c in devices.where((c) => c.rcdId == d.id))
          ...group(c, true),
      ],
    ];
    return Section(
      'Rząd ${row + 1}',
      action: row > 0 && row == board.rows - 1 && devices.isEmpty
          ? TextButton(
              onPressed: () => change(() => board.rows--),
              child: const Text('Usuń pusty rząd'),
            )
          : null,
      [
        Wrap(
          spacing: 4,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final d in devices)
              if (!here.contains(d.rcdId))
                if (devices.any((c) => c.rcdId == d.id))
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        width: 2,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Wrap(spacing: 4, children: group(d, false)),
                    ),
                  )
                else
                  ...group(d, false),
            OutlinedButton.icon(
              onPressed: () => edit(board.next(row), isNew: true),
              icon: const Icon(Icons.add),
              label: const Text('Dodaj aparat'),
            ),
          ],
        ),
      ],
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
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => change(() => board.rows++),
        icon: const Icon(Icons.table_rows_outlined),
        label: const Text('Dodaj rząd'),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: board.devices.any((d) => d.isCircuit) ? protocol : null,
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('Nowy protokół z tymi obwodami'),
      ),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text('Rozdzielnica ${board.name}'),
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
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Usuń rozdzielnicę',
            onPressed: remove,
          ),
        ],
      ),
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
