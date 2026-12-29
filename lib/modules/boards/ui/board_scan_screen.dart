import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'package:obwod/core/ui/camera_text.dart';
import 'package:obwod/modules/boards/data/board.dart';
import 'package:obwod/modules/boards/data/device.dart';
import 'package:obwod/modules/boards/data/marking.dart';

/// Środek podglądu, z którego czytamy: ułamek szerokości i wysokości.
const _window = Size(.5, .55);

/// Skanowanie aparatów po kolei od lewej. Kamera podpowiada, człowiek
/// sprawdza i dodaje; obraz nie opuszcza telefonu i nie jest zapisywany.
class BoardScanScreen extends StatefulWidget {
  const BoardScanScreen(
    this.board, {
    super.key,
    required this.onChange,
    this.camera = true,
  });
  final Board board;

  /// Zmiana rozdzielnicy z zapisem.
  final void Function(VoidCallback) onChange;

  /// Wyłączane w testach, gdzie nie ma aparatu.
  final bool camera;

  @override
  State<BoardScanScreen> createState() => BoardScanScreenState();
}

class BoardScanScreenState extends State<BoardScanScreen> {
  Board get board => widget.board;

  final votes = MarkingVotes();
  TextRecognizer? recognizer;
  CameraController? camera;
  String? error;
  bool busy = false, closing = false, torch = false;
  Future<void> current = Future.value();
  DateTime last = DateTime(0);

  late int row = board.ordered.lastOrNull?.row ?? 0;
  late Device draft = blank();
  final added = <Device>[];
  final name = TextEditingController();

  /// Pola poprawione ręcznie; kamera ich już nie zmienia.
  final picked = <String>{};
  bool ready = false;

  @override
  void initState() {
    super.initState();
    if (widget.camera) start();
  }

  Future<void> start() async {
    try {
      recognizer = TextRecognizer();
      final c = await openTextCamera(frame);
      if (!mounted) return await c.dispose();
      setState(() => camera = c);
    } catch (e) {
      if (mounted) setState(() => error = 'Nie udało się włączyć aparatu: $e');
    }
  }

  void frame(CameraImage image) {
    if (busy || closing || camera == null) return;
    if (DateTime.now().difference(last).inMilliseconds < 250) return;
    busy = true;
    current = scan(image).whenComplete(() {
      busy = false;
      last = DateTime.now();
    });
  }

  Future<void> scan(CameraImage image) async {
    try {
      final shot = cameraText(camera!, image);
      if (shot == null) return;
      final result = await recognizer!.processImage(shot.input);
      if (!mounted || closing) return;
      final area = Rect.fromCenter(
        center: shot.size.center(Offset.zero),
        width: shot.size.width * _window.width,
        height: shot.size.height * _window.height,
      );
      // tylko napisy w ramce, żeby nie mieszać z sąsiednim aparatem
      read([
        for (final block in result.blocks)
          for (final line in block.lines)
            if (area.contains(line.boundingBox.center)) line.text,
      ]);
    } catch (e) {
      if (mounted) setState(() => error = 'Błąd odczytu: $e');
    }
  }

  /// Nowe linie tekstu z ramki.
  void read(List<String> lines) {
    votes.add(readMarking(lines));
    final m = votes.result;
    if (m.isEmpty) return;
    final wasReady = ready;
    setState(() => apply(m));
    if (!wasReady && ready) HapticFeedback.mediumImpact();
  }

  void apply(Marking m) {
    bool free(String key) => !picked.contains(key);
    if (m.kind != null && free('kind')) draft.kind = m.kind!;
    if (m.curve != null && free('type')) draft.type = m.curve!;
    if (m.amps != null && free('amps')) draft.amps = m.amps!.toDouble();
    if (m.rcdMa != null && free('rcdMa')) draft.rcdMa = m.rcdMa;
    if (m.rcdType != null && free('rcdType')) draft.rcdType = m.rcdType!;
    if (m.maker != null && free('maker')) {
      if (m.maker != draft.maker) draft.model = '';
      draft.maker = m.maker!;
    }
    if (m.model != null && free('maker')) draft.model = m.model!;
    if (m.spdClass != null && free('spdClass')) draft.spdClass = m.spdClass!;
    if (free('poles')) {
      draft.poles = m.poles ?? (draft.kind == 'mcb' ? 1 : 2);
    }
    ready |= m.amps != null || m.spdClass != null;
  }

  void pick(String key, VoidCallback f) => setState(() {
    picked.add(key);
    f();
    ready = true;
  });

  void reset() {
    votes.clear();
    picked.clear();
    name.clear();
    ready = false;
    draft = blank();
  }

  /// Prądu nie przejmujemy z poprzedniego aparatu: ma być odczytany albo
  /// wybrany.
  Device blank() => board.next(row)..amps = null;

  /// Ogranicznik i „Inne” mogą nie mieć prądu znamionowego.
  bool get complete =>
      ready &&
      (draft.amps != null || const ['spd', 'other'].contains(draft.kind));

  void add() {
    final d = draft
      ..name = name.text.trim()
      ..cable = fitCable(draft.cable, draft.poles, draft.pen);
    if (!d.isCircuit) {
      d
        ..cable = ''
        ..rcdId = null;
    }
    if (!d.hasRcd) {
      d
        ..rcdMa = null
        ..rcdType = '';
    }
    widget.onChange(() => board.put(d));
    HapticFeedback.selectionClick();
    setState(() {
      added.add(d);
      reset();
    });
  }

  void undo() => setState(() {
    final d = added.removeLast();
    widget.onChange(() => board.remove(d));
    row = d.row;
    reset();
  });

  void nextRow() => setState(() {
    row++;
    if (row >= board.rows) widget.onChange(() => board.rows = row + 1);
    reset();
  });

  @override
  void dispose() {
    closing = true;
    name.dispose();
    camera?.dispose();
    // nie zamykamy rozpoznawania w środku czytania klatki
    final r = recognizer;
    if (r != null) current.whenComplete(r.close);
    super.dispose();
  }

  Widget chips<T>(
    String label,
    Map<T, String> options,
    T? value,
    void Function(T) select,
  ) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label),
        for (final e in options.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: e.key == value,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => select(e.key),
          ),
      ],
    ),
  );

  Widget preview() {
    final c = camera;
    if (c == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(error ?? 'Włączam aparat…'),
        ),
      );
    }
    return Center(
      child: CameraPreview(
        c,
        child: Center(
          child: FractionallySizedBox(
            widthFactor: _window.width,
            heightFactor: _window.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: ready ? Colors.greenAccent : Colors.white70,
                  width: 3,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final amps = [6, 10, 16, 20, 25, 32, 40, 63];
    final value = draft.amps?.round();
    return Scaffold(
      appBar: AppBar(
        title: Text('Rząd ${row + 1} · dodane: ${added.length}'),
        actions: [
          if (camera != null)
            IconButton(
              tooltip: 'Latarka',
              icon: Icon(torch ? Icons.flash_on : Icons.flash_off),
              onPressed: () async {
                torch = !torch;
                await camera!.setFlashMode(
                  torch ? FlashMode.torch : FlashMode.off,
                );
                if (mounted) setState(() {});
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(flex: 2, child: preview()),
            Expanded(
              flex: 3,
              child: ListView(
                padding: const EdgeInsets.all(10),
                children: [
                  Text(
                    ready
                        ? [
                            draft.spec,
                            draft.product,
                          ].where((s) => s.isNotEmpty).join(' · ')
                        : 'Ustaw jeden aparat w ramce, od lewej strony',
                    style: ready ? theme.titleLarge : theme.bodyMedium,
                  ),
                  chips('Rodzaj', deviceKinds, draft.kind, (v) {
                    pick('kind', () {
                      draft.kind = v;
                      if (!picked.contains('poles')) {
                        draft.poles = v == 'mcb' ? 1 : 2;
                      }
                    });
                  }),
                  if (draft.isCircuit)
                    chips(
                      'Char.',
                      {
                        for (final t in ['B', 'C', 'D']) t: t,
                      },
                      draft.type,
                      (v) => pick('type', () => draft.type = v),
                    ),
                  if (draft.kind != 'spd')
                    chips(
                      'Prąd [A]',
                      {
                        for (final a in {...amps, ?value}.toList()..sort())
                          a: '$a',
                      },
                      value,
                      (v) => pick('amps', () => draft.amps = v.toDouble()),
                    ),
                  chips(
                    'Bieguny',
                    {
                      for (final p in [1, 2, 3, 4]) p: '${p}P',
                    },
                    draft.poles,
                    (v) => pick('poles', () => draft.poles = v),
                  ),
                  if (draft.hasRcd) ...[
                    chips(
                      'IΔn [mA]',
                      {
                        for (final m in [30, 100, 300]) m: '$m',
                      },
                      draft.rcdMa,
                      (v) => pick('rcdMa', () => draft.rcdMa = v),
                    ),
                    chips(
                      'Typ RCD (sprawdź symbol)',
                      {for (final t in rcdTypes) t: t},
                      draft.rcdType,
                      (v) => pick('rcdType', () => draft.rcdType = v),
                    ),
                  ],
                  if (draft.kind == 'spd')
                    chips(
                      'Klasa',
                      {for (final k in spdClasses.keys) k: k},
                      draft.spdClass,
                      (v) => pick('spdClass', () => draft.spdClass = v),
                    ),
                  chips(
                    'Producent',
                    {
                      for (final m in {
                        ...makers,
                        if (draft.maker.isNotEmpty) draft.maker,
                      })
                        m: m,
                    },
                    draft.maker,
                    (v) => pick('maker', () {
                      if (v != draft.maker) draft.model = '';
                      draft.maker = v;
                    }),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: name,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Opis obwodu (np. Kuchnia gniazda)',
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: complete ? add : null,
                      icon: const Icon(Icons.add),
                      label: const Text('Dodaj aparat'),
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: added.isEmpty ? null : undo,
                        child: const Text('Cofnij'),
                      ),
                      TextButton(
                        onPressed: () => setState(reset),
                        child: const Text('Od nowa'),
                      ),
                      TextButton(
                        onPressed: board.row(row).isEmpty ? null : nextRow,
                        child: const Text('Następny rząd'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Koniec'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
