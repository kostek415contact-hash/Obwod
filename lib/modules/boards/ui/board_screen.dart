import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'package:obwod/core/app.dart';
import 'package:obwod/core/util/files.dart';
import 'package:obwod/core/ui/widgets.dart';
import 'package:obwod/modules/clients/data/clients.dart';
import 'package:obwod/modules/protocols/ui/protocol_editor.dart';
import 'package:obwod/modules/protocols/ui/protocols_screen.dart';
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
    final p = blankProtocol(widget.app)
      ..clientId = board.clientId
      ..place = widget.client.fullAddress;
    p.circuits.addAll(board.circuits({}));
    widget.app.protocols.save(p);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ProtocolEditor(widget.app, p)),
    );
  }

  bool get asTree => widget.app.settings.get('board.view') != 'rows';

  /// Aparaty pod swoim wyłącznikiem różnicowoprądowym.
  List<Widget> tree(Map<String, String> marks) {
    final out = <Widget>[];
    final seen = <String>{};
    void add(Device d, int depth) {
      if (!seen.add(d.id)) return;
      final card = tile(d, marks[d.id]!, marks, inTree: true);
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
      for (final c in board.ordered.where((c) => c.rcdId == d.id)) {
        add(c, depth + 1);
      }
    }

    for (final d in board.ordered) {
      if (board.byId(d.rcdId) == null) add(d, 0);
    }
    return out;
  }

  Widget tile(
    Device d,
    String mark,
    Map<String, String> marks, {
    bool inTree = false,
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
            if (inTree) 'rząd ${d.row + 1}',
            if (!inTree && behind != null) 'za ${marks[behind.id]}',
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: EditArea(
            presence,
            ListView(
              padding: const EdgeInsets.all(12),
              children: [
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
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Drzewo')),
                    ButtonSegment(value: false, label: Text('Rzędy')),
                  ],
                  selected: {asTree},
                  onSelectionChanged: (s) => setState(
                    () => widget.app.settings.set(
                      'board.view',
                      s.first ? 'tree' : 'rows',
                    ),
                  ),
                ),
                if (asTree) ...[
                  const SizedBox(height: 8),
                  ...tree(marks),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          edit(board.next(board.rows - 1), isNew: true),
                      icon: const Icon(Icons.add),
                      label: const Text('Dodaj aparat'),
                    ),
                  ),
                ],
                for (var r = 0; !asTree && r < board.rows; r++) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
                    child: Text(
                      'Rząd ${r + 1}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  for (final d in board.row(r)) tile(d, marks[d.id]!, marks),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () => edit(board.next(r), isNew: true),
                        icon: const Icon(Icons.add),
                        label: const Text('Dodaj aparat'),
                      ),
                      const Spacer(),
                      if (r > 0 && r == board.rows - 1 && board.row(r).isEmpty)
                        TextButton(
                          onPressed: () => change(() => board.rows--),
                          child: const Text('Usuń pusty rząd'),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                if (!asTree)
                  OutlinedButton.icon(
                    onPressed: () => change(() => board.rows++),
                    icon: const Icon(Icons.table_rows_outlined),
                    label: const Text('Dodaj rząd'),
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: board.devices.any((d) => d.isCircuit)
                      ? protocol
                      : null,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('Nowy protokół z tymi obwodami'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
