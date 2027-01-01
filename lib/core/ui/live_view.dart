import 'package:flutter/material.dart';

/// Ekran otwarty nad zakładką, który niczego nie trzyma w edycji: może
/// przyjmować zmiany z serwera i odświeża się sam. Bez tego zmiany czekają,
/// aż użytkownik wróci do zakładki.
class LiveView extends StatefulWidget {
  const LiveView(this.changes, this.builder, {super.key});

  /// Rośnie, gdy przyszły nowe dane.
  final Listenable changes;

  /// Za każdym razem nowy widżet, żeby przeczytał dane od nowa.
  final Widget Function() builder;

  static final _open = <_LiveViewState>{};

  /// Czy na wierzchu jest taki ekran (a nie edycja ani okno).
  static bool get onTop => _open.any(
    (s) => s.mounted && (ModalRoute.of(s.context)?.isCurrent ?? false),
  );

  @override
  State<LiveView> createState() => _LiveViewState();
}

class _LiveViewState extends State<LiveView> {
  @override
  void initState() {
    super.initState();
    LiveView._open.add(this);
  }

  @override
  void dispose() {
    LiveView._open.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.changes,
    builder: (_, _) => widget.builder(),
  );
}
