import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:obwod/core/ui/motion.dart';

/// Schematy podłączenia miernika do instrukcji, rysowane w programie.
typedef _Setup = ({
  bool on,
  bool rcd,
  Offset first,
  Offset second,
  String caption,
});

const _l = 40.0, _n = 75.0, _pe = 110.0;

const _setups = <String, _Setup>{
  'continuity': (
    on: false,
    rcd: false,
    first: Offset(112, _pe),
    second: Offset(286, _pe),
    caption: 'Od PE w rozdzielnicy do styku ochronnego w punkcie.',
  ),
  'insulation': (
    on: false,
    rcd: false,
    first: Offset(150, _l),
    second: Offset(190, _pe),
    caption: 'Wyłączone, odbiorniki odłączone. Powtórz dla L-N i N-PE.',
  ),
  'loop': (
    on: true,
    rcd: false,
    first: Offset(276, _l),
    second: Offset(296, _pe),
    caption: 'Pod napięciem, w punkcie: między L i PE.',
  ),
  'rcd': (
    on: true,
    rcd: true,
    first: Offset(276, _l),
    second: Offset(296, _pe),
    caption: 'Pod napięciem, w punkcie za wyłącznikiem różnicowoprądowym.',
  ),
};

/// Ile trwa ruch na schemacie; potem staje, dotknięcie puszcza go znowu.
const _run = Duration(seconds: 20);

/// Schemat dla rozdziału o danym [id]; pusty, gdy go nie ma.
class MeasurementDiagram extends StatefulWidget {
  const MeasurementDiagram(this.id, {super.key});
  final String id;

  @override
  State<MeasurementDiagram> createState() => _MeasurementDiagramState();
}

class _MeasurementDiagramState extends State<MeasurementDiagram>
    with SingleTickerProviderStateMixin {
  late final AnimationController move = AnimationController(
    vsync: this,
    duration: _run,
  );

  void play() {
    if (!motionOff(context) && hasDiagram) move.forward(from: 0);
  }

  bool get hasDiagram =>
      _setups.containsKey(widget.id) || _sketches.containsKey(widget.id);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (move.value == 0) play();
  }

  @override
  void didUpdateWidget(MeasurementDiagram old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) play();
  }

  @override
  void dispose() {
    move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final setup = _setups[widget.id];
    final sketch = _sketches[widget.id];
    final CustomPainter painter;
    final String caption;
    if (setup != null) {
      painter = _Painter(setup, ink, move);
      caption = setup.caption;
    } else if (sketch != null) {
      painter = _SketchPainter(widget.id, ink, move);
      caption = sketch;
    } else {
      return const SizedBox.shrink();
    }
    return Column(
      children: [
        GestureDetector(
          onTap: play,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: AspectRatio(
              aspectRatio: 340 / 200,
              child: CustomPaint(painter: painter),
            ),
          ),
        ),
        Text(
          caption,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Schematy inne niż „rozdzielnica i punkt”, z podpisami.
const _sketches = {
  'earth': 'Metoda 3-biegunowa: uziom i obie sondy w jednej linii.',
  'lightning':
      'Każdy uziom osobno, przy rozłączonym zacisku probierczym; '
      'uziom i sondy w jednej linii.',
  'functional':
      'Pod napięciem: kolejność faz L1, L2, L3. Położenie L w gniazdach '
      'sprawdź osobno.',
  'cables':
      'Kabel odłączony z obu końców. Mierz każdą parę żył, potem rozładuj.',
  'motors':
      'Uzwojenia względem obudowy, a gdy są rozdzielone, także między sobą.',
  'switches': 'Między biegunami, względem obudowy i przez otwarty tor.',
  'transformers': 'GN–DN, GN–obudowa i DN–obudowa.',
};

/// Kreski płynące po przewodzie pod napięciem.
void _flow(Canvas canvas, Offset from, Offset to, double seconds) {
  final length = (to - from).distance;
  final step = (to - from) / length;
  final paint = Paint()
    ..color = Colors.white.withValues(alpha: .75)
    ..strokeWidth = 2.5
    ..strokeCap = StrokeCap.round;
  for (var at = (seconds * 16) % 16; at < length - 5; at += 16) {
    canvas.drawLine(from + step * at, from + step * (at + 5), paint);
  }
}

/// Miernik z przewodami; końcówki sond pulsują.
void _meter(
  Canvas canvas,
  Color ink,
  List<(Offset, Color)> probes,
  double seconds,
) {
  Paint line(Color c, double width) => Paint()
    ..color = c
    ..strokeWidth = width
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(150, 148, 90, 46),
      const Radius.circular(8),
    ),
    line(ink, 2),
  );
  _label(canvas, 'MIERNIK', const Offset(171, 165), ink);
  // okres 2 s: po zatrzymaniu poświata znika
  final wave = (1 - math.cos(seconds * math.pi)) / 2;
  for (final (i, (to, color)) in probes.indexed) {
    final from = Offset(165 + 60 * i / math.max(1, probes.length - 1), 148);
    canvas.drawPath(
      Path()
        ..moveTo(from.dx, from.dy)
        ..quadraticBezierTo(to.dx, 148, to.dx, to.dy),
      line(color, 2),
    );
    canvas.drawCircle(
      to,
      5 + 6 * wave,
      Paint()..color = color.withValues(alpha: .3 * wave),
    );
    canvas.drawCircle(to, 5, Paint()..color = color);
  }
}

void _label(
  Canvas canvas,
  String value,
  Offset at,
  Color color, [
  double size = 11,
]) {
  TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontSize: size,
          fontFamily: 'DejaVu',
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )
    ..layout()
    ..paint(canvas, at)
    ..dispose();
}

class _SketchPainter extends CustomPainter {
  _SketchPainter(this.id, this.ink, this.move) : super(repaint: move);
  final String id;
  final Color ink;
  final Animation<double> move;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 340);
    final seconds = move.value * _run.inSeconds;
    Paint line(Color c, [double width = 2.5]) => Paint()
      ..color = c
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void wire(Offset a, Offset b, Color c, [double width = 4]) =>
        canvas.drawLine(a, b, line(c, width));
    void text(String value, double x, double y, [Color? c]) =>
        _label(canvas, value, Offset(x, y), c ?? ink);

    switch (id) {
      case 'earth' || 'lightning':
        canvas.drawLine(
          const Offset(8, 96),
          const Offset(332, 96),
          line(ink, 1),
        );
        if (id == 'lightning') {
          wire(const Offset(40, 14), const Offset(40, 80), ink, 3);
          text('odprowadzający', 48, 30);
          text('zacisk rozłączony', 48, 70);
        }
        // sonda napięciowa w 62% odległości do prądowej
        for (final (x, name, color) in [
          (40.0, 'E · uziom', Colors.green),
          (200.0, 'S · ok. 62%', Colors.blue),
          (298.0, 'H · prądowa', Colors.red),
        ]) {
          wire(Offset(x, 84), Offset(x, 122), color, 5);
          text(name, x - 30, 128);
        }
        _meter(canvas, ink, const [
          (Offset(40, 96), Colors.green),
          (Offset(200, 96), Colors.blue),
          (Offset(298, 96), Colors.red),
        ], seconds);
      case 'functional':
        for (final (i, color) in [
          Colors.brown,
          Colors.grey,
          Colors.blueGrey,
        ].indexed) {
          final y = 30.0 + 30 * i;
          text('L${i + 1}', 14, y - 14, color);
          wire(Offset(14, y), Offset(326, y), color, 3);
          _flow(canvas, Offset(14, y), Offset(326, y), seconds);
        }
        _meter(canvas, ink, const [
          (Offset(110, 30), Colors.red),
          (Offset(195, 60), Colors.orange),
          (Offset(280, 90), Colors.yellow),
        ], seconds);
      case 'cables':
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(20, 24, 300, 96),
            const Radius.circular(44),
          ),
          line(ink, 2),
        );
        text('kabel odłączony z obu końców', 92, 6);
        for (final (y, name, color) in [
          (48.0, 'L', Colors.brown),
          (72.0, 'N', Colors.blue),
          (96.0, 'PE', Colors.green),
        ]) {
          wire(Offset(40, y), Offset(300, y), color);
          text(name, 44, y - 15, color);
        }
        _meter(canvas, ink, const [
          (Offset(130, 48), Colors.red),
          (Offset(260, 96), Colors.orange),
        ], seconds);
      case 'motors':
        canvas.drawCircle(const Offset(170, 68), 58, line(ink));
        for (final (x, name) in [(142.0, 'U'), (170.0, 'V'), (198.0, 'W')]) {
          final path = Path()..moveTo(x, 40);
          for (var i = 0; i < 3; i++) {
            path.relativeQuadraticBezierTo(11, 9, 0, 18);
          }
          canvas.drawPath(path, line(Colors.brown));
          text(name, x - 3, 24);
        }
        wire(const Offset(228, 100), const Offset(300, 100), Colors.green, 3);
        text('obudowa (PE)', 244, 106, Colors.green);
        _meter(canvas, ink, const [
          (Offset(142, 94), Colors.red),
          (Offset(284, 100), Colors.orange),
        ], seconds);
      case 'switches':
        canvas.drawRect(const Rect.fromLTWH(96, 30, 148, 74), line(ink, 1.5));
        for (final (i, x) in [124.0, 170.0, 216.0].indexed) {
          wire(Offset(x, 16), Offset(x, 52), Colors.brown);
          wire(Offset(x, 52), Offset(x, 82), ink, 3);
          wire(Offset(x, 82), Offset(x, 122), Colors.brown);
          text('L${i + 1}', x - 7, 2);
        }
        text('tory zamknięte', 250, 62);
        _meter(canvas, ink, const [
          (Offset(124, 122), Colors.red),
          (Offset(170, 122), Colors.orange),
        ], seconds);
      case 'transformers':
        canvas.drawRect(const Rect.fromLTWH(70, 18, 200, 100), line(ink));
        canvas.drawCircle(const Offset(147, 68), 36, line(Colors.brown, 4));
        canvas.drawCircle(const Offset(193, 68), 36, line(Colors.blue, 4));
        text('GN', 88, 28, Colors.brown);
        text('DN', 238, 28, Colors.blue);
        _meter(canvas, ink, const [
          (Offset(130, 100), Colors.red),
          (Offset(210, 100), Colors.orange),
        ], seconds);
    }
  }

  @override
  bool shouldRepaint(_SketchPainter old) => old.id != id || old.ink != ink;
}

class _Painter extends CustomPainter {
  _Painter(this.s, this.ink, this.move) : super(repaint: move);
  final _Setup s;
  final Color ink;
  final Animation<double> move;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 340);
    Paint line(Color c, [double width = 2.5]) => Paint()
      ..color = c
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void text(String value, Offset at, {double size = 11, Color? color}) {
      TextPainter(
          text: TextSpan(
            text: value,
            style: TextStyle(
              color: color ?? ink,
              fontSize: size,
              fontFamily: 'DejaVu',
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )
        ..layout()
        ..paint(canvas, at)
        ..dispose();
    }

    // rozdzielnica i punkt
    canvas.drawRect(const Rect.fromLTWH(8, 18, 118, 110), line(ink, 1.5));
    text('rozdzielnica', const Offset(10, 3));
    canvas.drawCircle(const Offset(316, 75), 20, line(ink, 1.5));
    for (final x in [309.0, 323.0]) {
      canvas.drawCircle(Offset(x, 75), 3, Paint()..color = ink);
    }
    text('punkt', const Offset(297, 18));

    // przewody
    for (final (y, name, color) in [
      (_l, 'L', Colors.brown),
      (_n, 'N', Colors.blue),
      (_pe, 'PE', Colors.green),
    ]) {
      text(name, Offset(14, y - 14), color: color);
      final wire = line(color);
      if (y == _pe) {
        canvas.drawLine(Offset(14, y), Offset(300, y), wire);
        canvas.drawLine(const Offset(300, _pe), const Offset(305, 90), wire);
      } else {
        // aparat: zamknięty prosty, otwarty z podniesionym stykiem
        canvas.drawLine(Offset(14, y), Offset(52, y), wire);
        canvas.drawLine(
          Offset(52, y),
          Offset(76, s.on ? y : y - 14),
          line(ink),
        );
        canvas.drawLine(Offset(76, y), Offset(297, y), wire);
        if (y == _l) {
          canvas.drawLine(const Offset(297, _l), const Offset(307, 58), wire);
        }
      }
    }
    text(s.on ? 'załączone' : 'WYŁĄCZONE', const Offset(42, 114), size: 9);
    if (s.rcd) {
      final box = const Rect.fromLTWH(86, 30, 30, 56);
      canvas.drawRect(box, line(ink, 1.5));
      text('RCD', const Offset(90, 87), size: 9);
    }

    final seconds = move.value * _run.inSeconds;
    if (s.on) {
      // za wyłącznikiem faza płynie aż do punktu
      _flow(canvas, const Offset(14, _l), const Offset(297, _l), seconds);
    }
    _meter(canvas, ink, [
      (s.first, Colors.red),
      (s.second, Colors.orange),
    ], seconds);
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s || old.ink != ink;
}
