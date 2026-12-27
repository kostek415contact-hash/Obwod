import 'dart:math';

import 'package:flutter/material.dart';

import 'package:obwod/core/util/pdf_job.dart';

/// Okno z paskiem i procentami na czas [work]. Gdy się nie uda, mówi dlaczego
/// i zwraca null.
Future<T?> withProgress<T>(
  BuildContext context,
  String title,
  Future<T> Function(Report report) work,
) async {
  final done = ValueNotifier<double>(0);
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  final route = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(canPop: false, child: ProgressBox(title, done)),
  );
  navigator.push(route);
  try {
    // postęp nigdy się nie cofa
    return await work((v) => done.value = max(done.value, min(v, 1)));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Nie udało się: $e')));
    return null;
  } finally {
    navigator.removeRoute(route);
    // okno jeszcze przez chwilę słucha licznika, więc zwalniamy go po nim
    route.completed.whenComplete(done.dispose);
  }
}

class ProgressBox extends StatelessWidget {
  const ProgressBox(this.title, this.done, {super.key});
  final String title;
  final ValueNotifier<double> done;

  @override
  Widget build(BuildContext context) => AlertDialog(
    content: SizedBox(
      width: 280,
      child: ValueListenableBuilder(
        valueListenable: done,
        builder: (_, value, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$title ${(value * 100).floor()}%'),
            const SizedBox(height: 14),
            LinearProgressIndicator(value: value, minHeight: 8),
          ],
        ),
      ),
    ),
  );
}
