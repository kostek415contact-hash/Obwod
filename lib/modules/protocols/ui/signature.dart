import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:obwod/core/ui/theme.dart';
import 'package:obwod/core/util/legal.dart';
import 'package:obwod/core/ui/widgets.dart';

/// Podpis klienta: kreski w polu 1000×500 i odcisk podpisanej treści.
/// Trzymany jako tekst, więc synchronizuje się razem z protokołem.
class Signature {
  Signature(this.name, this.signedAt, this.print, this.strokes);
  final String name, print;
  final int signedAt;
  final List<List<int>> strokes;

  static Signature? decode(String text) {
    if (text.isEmpty) return null;
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      return Signature(j['n'] as String, j['d'] as int, j['h'] as String, [
        for (final s in j['s'] as List) (s as List).cast<int>().toList(),
      ]);
    } on Object {
      return null;
    }
  }

  String encode() =>
      jsonEncode({'n': name, 'd': signedAt, 'h': print, 's': strokes});

  String get date {
    final d = DateTime.fromMillisecondsSinceEpoch(signedAt);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year}';
  }

  String get svg {
    final path = StringBuffer();
    for (final s in strokes) {
      if (s.length < 2) continue;
      path.write('M${s[0]} ${s[1]}');
      // kropka też ma być widoczna
      if (s.length == 2) path.write('l1 1');
      for (var i = 2; i + 1 < s.length; i += 2) {
        path.write('L${s[i]} ${s[i + 1]}');
      }
    }
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 500">'
        '<path d="$path" fill="none" stroke="#000" stroke-width="7" '
        'stroke-linecap="round" stroke-linejoin="round"/></svg>';
  }

  /// Pomija wartości puste, żeby pola dodane w nowszych wersjach programu
  /// nie unieważniały starych podpisów.
  static String fingerprint(Object content) {
    Object? clean(Object? v) => switch (v) {
      Map() => {
        for (final e in v.entries)
          if (e.value != null && e.value != '' && e.value != false)
            e.key: clean(e.value),
      },
      List() => [for (final x in v) clean(x)],
      _ => v,
    };
    return sha256.convert(utf8.encode(jsonEncode(clean(content)))).toString();
  }
}

/// Rysuje zapisane kreski przeskalowane do dostępnej szerokości.
class SignaturePainter extends CustomPainter {
  SignaturePainter(this.strokes, this.color);
  final List<List<int>> strokes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 1000;
    final pen = Paint()
      ..color = color
      ..strokeWidth = 7 * k
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      final path = Path()..moveTo(s[0] * k, s[1] * k);
      for (var i = 0; i + 1 < s.length; i += 2) {
        path.lineTo(s[i] * k, s[i + 1] * k);
      }
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(SignaturePainter old) => true;
}

/// Ekran, na którym klient podpisuje się palcem.
class SignatureScreen extends StatefulWidget {
  const SignatureScreen({
    super.key,
    required this.name,
    required this.print,
    required this.statement,
    this.administrator = '',
    this.scope = signatureScope,
    this.purpose = 'odbioru protokołu',
  });
  final String name, print, statement, administrator, scope, purpose;

  @override
  State<SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends State<SignatureScreen> {
  late final name = TextEditingController(text: widget.name);
  final strokes = <List<int>>[];
  int? finger;

  /// Samo pole podpisu, telefon poziomo.
  bool full = false;

  void fullScreen(bool on) {
    FocusScope.of(context).unfocus();
    SystemChrome.setEnabledSystemUIMode(
      on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    SystemChrome.setPreferredOrientations(
      on
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const [],
    );
    setState(() => full = on);
  }

  @override
  void dispose() {
    if (full) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(const []);
    }
    name.dispose();
    super.dispose();
  }

  void point(PointerEvent e, double width) {
    final k = 1000 / width;
    final x = (e.localPosition.dx * k).round().clamp(0, 1000);
    final y = (e.localPosition.dy * k).round().clamp(0, 500);
    setState(() => strokes.last.addAll([x, y]));
  }

  void save() {
    Navigator.pop(
      context,
      Signature(
        name.text.trim(),
        DateTime.now().millisecondsSinceEpoch,
        widget.print,
        strokes,
      ),
    );
  }

  Widget pad() => Center(
    child: AspectRatio(
      aspectRatio: 2,
      child: LayoutBuilder(
        builder: (context, box) => Listener(
          key: const Key('pole podpisu'),
          behavior: HitTestBehavior.opaque,
          // tylko jeden palec naraz, żeby dłoń nie dorysowała
          onPointerDown: (e) {
            if (finger != null) return;
            FocusScope.of(context).unfocus();
            finger = e.pointer;
            strokes.add([]);
            point(e, box.maxWidth);
          },
          onPointerMove: (e) {
            if (e.pointer == finger) point(e, box.maxWidth);
          },
          onPointerUp: (e) {
            if (e.pointer == finger) finger = null;
          },
          onPointerCancel: (e) {
            if (e.pointer == finger) finger = null;
          },
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.grey),
            ),
            child: CustomPaint(
              painter: SignaturePainter(strokes, Colors.black),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> details() => [
    Text(widget.statement),
    Text(widget.scope, style: const TextStyle(fontSize: 12)),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: privacy,
        child: const Text('Informacja o danych osobowych'),
      ),
    ),
    const SizedBox(height: 8),
    TextField(
      controller: name,
      textInputAction: TextInputAction.done,
      textCapitalization: TextCapitalization.words,
      onChanged: (_) => setState(() {}),
      decoration: const InputDecoration(
        labelText: 'Imię i nazwisko podpisującego',
        border: OutlineInputBorder(),
      ),
    ),
  ];

  void privacy() => showMessage(
    context,
    'Dane osobowe',
    privacyNotice(widget.administrator, widget.purpose),
  );

  Widget buttons() {
    final length = strokes.fold(0, (sum, s) => sum + s.length);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      children: [
        TextButton(
          onPressed: () => setState(strokes.clear),
          child: const Text('Wyczyść'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Palette.of(context).accent,
            foregroundColor: Palette.of(context).onAccent,
          ),
          // pojedyncze dotknięcie to nie podpis
          onPressed: length < 20 || name.text.trim().isEmpty ? null : save,
          child: const Text('Zapisz podpis'),
        ),
      ],
    );
  }

  Widget fullPad() => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) fullScreen(false);
    },
    child: Scaffold(
      body: SafeArea(
        minimum: const EdgeInsets.all(8),
        child: Column(
          children: [
            Expanded(child: pad()),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => setState(strokes.clear),
                  child: const Text('Wyczyść'),
                ),
                FilledButton(
                  onPressed: () => fullScreen(false),
                  child: const Text('Gotowe'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (full) return fullPad();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Podpis klienta'),
        actions: [
          IconButton(
            tooltip: 'Cały ekran',
            icon: const Icon(Icons.fullscreen),
            onPressed: () => fullScreen(true),
          ),
        ],
      ),
      // klawiatura przykrywa dół ekranu zamiast ściskać pole podpisu
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, box) => box.maxWidth > box.maxHeight
                // poziomo: opis z boku, pole na całą wysokość
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: box.maxWidth * 0.36,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: details(),
                                ),
                              ),
                            ),
                            buttons(),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: pad()),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...details(),
                      const SizedBox(height: 12),
                      Expanded(child: pad()),
                      const SizedBox(height: 12),
                      buttons(),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
