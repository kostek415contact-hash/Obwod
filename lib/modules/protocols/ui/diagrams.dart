import 'package:flutter/material.dart';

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

/// Schemat dla rozdziału o danym [id]; pusty, gdy go nie ma.
class MeasurementDiagram extends StatelessWidget {
  const MeasurementDiagram(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    if (id == 'earth') {
      return Column(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: AspectRatio(
              aspectRatio: 340 / 200,
              child: CustomPaint(
                painter: _EarthPainter(Theme.of(context).colorScheme.onSurface),
              ),
            ),
          ),
          Text(
            'Metoda 3-biegunowa: uziom i obie sondy w jednej linii.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      );
    }
    final setup = _setups[id];
    if (setup == null) return const SizedBox.shrink();
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: AspectRatio(
            aspectRatio: 340 / 200,
            child: CustomPaint(
              painter: _Painter(setup, Theme.of(context).colorScheme.onSurface),
            ),
          ),
        ),
        Text(
          setup.caption,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, this.ink);
  final _Setup s;
  final Color ink;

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

    // miernik z sondami
    final meter = RRect.fromRectAndRadius(
      const Rect.fromLTWH(150, 148, 90, 46),
      const Radius.circular(8),
    );
    canvas.drawRRect(meter, line(ink, 2));
    text('MIERNIK', const Offset(171, 165));
    for (final (to, from, color) in [
      (s.first, const Offset(165, 148), Colors.red),
      (s.second, const Offset(225, 148), Colors.orange),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy)
          ..quadraticBezierTo(to.dx, 148, to.dx, to.dy),
        line(color, 2),
      );
      canvas.drawCircle(to, 5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s || old.ink != ink;
}

class _EarthPainter extends CustomPainter {
  _EarthPainter(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 340);
    Paint line(Color c, [double width = 2.5]) => Paint()
      ..color = c
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    void text(String value, Offset at) {
      TextPainter(
          text: TextSpan(
            text: value,
            style: TextStyle(
              color: ink,
              fontSize: 10,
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

    canvas.drawRect(const Rect.fromLTWH(120, 8, 100, 36), line(ink, 1.5));
    text('miernik', const Offset(147, 19));
    canvas.drawLine(const Offset(8, 110), const Offset(332, 110), line(ink, 1));
    // uziom, sonda napięciowa w 62% odległości do prądowej
    for (final (x, name, color, from) in [
      (40.0, 'E · uziom', Colors.green, 135.0),
      (200.0, 'S · ok. 62%', Colors.blue, 170.0),
      (298.0, 'H · prądowa', Colors.red, 205.0),
    ]) {
      canvas.drawLine(Offset(from, 44), Offset(x, 96), line(color, 2));
      canvas.drawLine(Offset(x, 96), Offset(x, 140), line(color, 5));
      text(name, Offset(x - 30, 148));
    }
  }

  @override
  bool shouldRepaint(_EarthPainter old) => old.ink != ink;
}
