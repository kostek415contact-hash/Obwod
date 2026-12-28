import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:obwod/core/ui/widgets.dart';

/// Wymiary kartki w pikselach; proporcje jak A4 poziomo.
const sketchSize = Size(1600, 1130);

enum SketchTool {
  pen('Odręcznie', Icons.gesture),
  line('Linia', Icons.horizontal_rule),
  box('Prostokąt', Icons.crop_square),
  circle('Okrąg', Icons.circle_outlined),
  text('Tekst', Icons.title),
  point('Punkt', Icons.pin_drop_outlined);

  const SketchTool(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _Shape {
  _Shape(this.tool, this.color, this.points, [this.text = '']);
  final SketchTool tool;
  final Color color;
  final List<Offset> points;
  final String text;
}

/// Punkt protokołu do zaznaczenia na szkicu; numer jak w tabeli wyników.
typedef SketchPoint = ({int number, String label, Color color});

/// Prosty rysunek na białej kartce; zwraca obraz PNG.
class SketchScreen extends StatefulWidget {
  const SketchScreen({this.points = const [], super.key});
  final List<SketchPoint> points;
  @override
  State<SketchScreen> createState() => _SketchScreenState();
}

class _SketchScreenState extends State<SketchScreen> {
  final shapes = <_Shape>[];
  SketchTool tool = SketchTool.pen;
  Color color = Colors.black;
  _Shape? drawing;

  /// Zdjęcie pod rysunkiem, np. rozdzielnicy albo rzutu.
  ui.Image? photo;

  bool get empty => shapes.isEmpty && photo == null;

  Future<void> background({bool camera = false}) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = camera
          ? await ImagePicker().pickImage(source: ImageSource.camera)
          : await openFile(
              acceptedTypeGroups: const [
                XTypeGroup(
                  label: 'Zdjęcia',
                  extensions: ['jpg', 'jpeg', 'png'],
                  mimeTypes: ['image/jpeg', 'image/png'],
                ),
              ],
            );
      if (file == null) return;
      // duże zdjęcie z telefonu nie musi być większe niż kartka
      final codec = await ui.instantiateImageCodec(
        await file.readAsBytes(),
        targetWidth: sketchSize.width.round(),
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) return;
      setState(() {
        photo?.dispose();
        photo = frame.image;
      });
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Nie udało się wczytać zdjęcia: $e')),
      );
    }
  }

  @override
  void dispose() {
    photo?.dispose();
    super.dispose();
  }

  /// Numer punktu wybranego do postawienia; bez wyboru idzie kolejny.
  int? chosen;

  List<SketchPoint> get unplaced {
    final placed = {
      for (final s in shapes)
        if (s.tool == SketchTool.point) s.text,
    };
    return [
      for (final p in widget.points)
        if (!placed.contains('${p.number}')) p,
    ];
  }

  SketchPoint? get next {
    final left = unplaced;
    return left.where((p) => p.number == chosen).firstOrNull ??
        left.firstOrNull;
  }

  void start(Offset at) {
    if (tool == SketchTool.text || tool == SketchTool.point) return;
    setState(() {
      drawing = _Shape(tool, color, [at, at]);
      shapes.add(drawing!);
    });
  }

  void move(Offset at) {
    final d = drawing;
    if (d == null) return;
    setState(() {
      if (d.tool == SketchTool.pen) {
        d.points.add(at);
      } else {
        d.points[1] = at;
      }
    });
  }

  Future<void> write(Offset at) async {
    if (tool == SketchTool.point) {
      if (next case final p?) {
        setState(
          () => shapes.add(
            _Shape(SketchTool.point, p.color, [at], '${p.number}'),
          ),
        );
      }
      return;
    }
    if (tool != SketchTool.text) return;
    final v = await askFields(context, 'Napis na rysunku', {'Treść': ''});
    if (v == null || v[0].trim().isEmpty || !mounted) return;
    setState(
      () => shapes.add(_Shape(SketchTool.text, color, [at], v[0].trim())),
    );
  }

  Future<void> save() async {
    final recorder = ui.PictureRecorder();
    _Painter(shapes, photo).paint(Canvas(recorder), sketchSize);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      sketchSize.width.round(),
      sketchSize.height.round(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (data != null && mounted) {
      Navigator.pop(context, data.buffer.asUint8List());
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: empty,
    onPopInvokedWithResult: (popped, _) async {
      if (popped) return;
      if (await confirm(context, 'Porzucić rysunek?') && context.mounted) {
        setState(() {
          shapes.clear();
          photo = null;
        });
        Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Rysunek'),
        actions: [
          PopupMenuButton<VoidCallback>(
            tooltip: 'Zdjęcie w tle',
            icon: const Icon(Icons.add_photo_alternate_outlined),
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              if (Platform.isAndroid)
                PopupMenuItem(
                  value: () => background(camera: true),
                  child: const Text('Aparat'),
                ),
              PopupMenuItem(value: background, child: const Text('Z pliku')),
              if (photo != null)
                PopupMenuItem(
                  value: () => setState(() => photo = null),
                  child: const Text('Usuń tło'),
                ),
            ],
          ),
          IconButton(
            onPressed: shapes.isEmpty
                ? null
                : () => setState(shapes.removeLast),
            icon: const Icon(Icons.undo),
            tooltip: 'Cofnij',
          ),
          TextButton(
            onPressed: empty ? null : save,
            child: const Text('Zapisz'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in SketchTool.values)
                  if (t != SketchTool.point || widget.points.isNotEmpty)
                    ChoiceChip(
                      avatar: Icon(t.icon, size: 18),
                      label: Text(t.label),
                      showCheckmark: false,
                      selected: tool == t,
                      onSelected: (_) => setState(() => tool = t),
                    ),
                for (final (name, value) in [
                  ('czarny', Colors.black),
                  ('czerwony', Colors.red),
                  ('niebieski', Colors.blue),
                ])
                  IconButton(
                    tooltip: name,
                    isSelected: color == value,
                    onPressed: () => setState(() => color = value),
                    icon: Icon(
                      color == value ? Icons.check_circle : Icons.circle,
                      color: value == Colors.black ? Colors.grey : value,
                    ),
                  ),
              ],
            ),
          ),
          if (tool == SketchTool.point)
            SizedBox(
              height: 48,
              child: unplaced.isEmpty
                  ? const Center(child: Text('Wszystkie punkty są na szkicu.'))
                  : ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      children: [
                        for (final p in unplaced)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text('${p.number} · ${p.label}'),
                              selected: next?.number == p.number,
                              onSelected: (_) =>
                                  setState(() => chosen = p.number),
                            ),
                          ),
                      ],
                    ),
            ),
          Expanded(
            child: Center(
              child: FittedBox(
                child: GestureDetector(
                  onPanStart: (d) => start(d.localPosition),
                  onPanUpdate: (d) => move(d.localPosition),
                  onPanEnd: (_) => drawing = null,
                  onTapUp: (d) => write(d.localPosition),
                  child: CustomPaint(
                    size: sketchSize,
                    painter: _Painter(shapes, photo),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Painter extends CustomPainter {
  _Painter(this.shapes, this.photo);
  final List<_Shape> shapes;
  final ui.Image? photo;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    if (photo case final image?) {
      paintImage(
        canvas: canvas,
        rect: Offset.zero & size,
        image: image,
        fit: BoxFit.contain,
      );
    }
    for (final s in shapes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = 4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      switch (s.tool) {
        case SketchTool.point:
          final at = s.points.first;
          canvas.drawCircle(at, 30, Paint()..color = s.color);
          final number = TextPainter(
            text: TextSpan(
              text: s.text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontFamily: 'DejaVu',
                fontWeight: FontWeight.bold,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          number
            ..paint(canvas, at - Offset(number.width / 2, number.height / 2))
            ..dispose();
        case SketchTool.pen:
          final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
          for (final p in s.points.skip(1)) {
            path.lineTo(p.dx, p.dy);
          }
          canvas.drawPath(path, paint);
        case SketchTool.line:
          canvas.drawLine(s.points[0], s.points[1], paint);
        case SketchTool.box:
          canvas.drawRect(Rect.fromPoints(s.points[0], s.points[1]), paint);
        case SketchTool.circle:
          canvas.drawOval(Rect.fromPoints(s.points[0], s.points[1]), paint);
        case SketchTool.text:
          TextPainter(
              text: TextSpan(
                text: s.text,
                style: TextStyle(color: s.color, fontSize: 40),
              ),
              textDirection: TextDirection.ltr,
            )
            ..layout()
            ..paint(canvas, s.points.first)
            ..dispose();
      }
    }
  }

  // lista zmienia się w miejscu, więc rysujemy przy każdym odświeżeniu
  @override
  bool shouldRepaint(_Painter old) => true;
}
