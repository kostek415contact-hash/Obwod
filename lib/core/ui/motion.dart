import 'package:flutter/material.dart';

/// Wspólne, krótkie animacje. Wyłączone animacje (w programie albo w
/// systemie) sprawiają, że wszystko pojawia się od razu.
const quick = Duration(milliseconds: 180);
const smooth = Duration(milliseconds: 260);

bool motionOff(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Przejście między ekranami: nowy delikatnie wjeżdża i się rozjaśnia.
class SoftTransitions extends PageTransitionsBuilder {
  const SoftTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (motionOff(context)) return child;
    final curve = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(.05, 0),
          end: Offset.zero,
        ).animate(curve),
        child: child,
      ),
    );
  }
}

/// Jednorazowe wejście: zanik i lekki ruch w górę. [order] opóźnia kolejne
/// elementy, żeby lista układała się od góry.
class Appear extends StatefulWidget {
  const Appear({super.key, required this.child, this.order = 0});
  final Widget child;
  final int order;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_value != null) return;
    // tylko elementy widoczne od początku; przy przewijaniu nic nie miga
    final fresh = _Fresh.of(context);
    if (motionOff(context) || !fresh || widget.order > 8) {
      _value = kAlwaysCompleteAnimation;
      return;
    }
    final total = 220 + widget.order * 30;
    final c = _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: total),
    )..forward();
    _value = CurvedAnimation(
      parent: c,
      curve: Interval(widget.order * 30 / total, 1, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _value!,
    child: AnimatedBuilder(
      animation: _value!,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, 14 * (1 - _value!.value)),
        child: child,
      ),
      child: widget.child,
    ),
  );
}

/// Zaznacza pierwszą klatkę ekranu dla [Appear].
class _Fresh extends InheritedWidget {
  const _Fresh(this.state, {required super.child});
  final _AppearListState state;

  static bool of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Fresh>()?.state.fresh ?? true;

  @override
  bool updateShouldNotify(_Fresh old) => false;
}

/// Lista budująca tylko widoczne wiersze; pierwsze pojawiają się po kolei.
class AppearList extends StatefulWidget {
  const AppearList({
    super.key,
    required this.count,
    required this.item,
    this.padding,
    this.header = const [],
  });
  final int count;
  final Widget Function(BuildContext context, int index) item;
  final EdgeInsetsGeometry? padding;

  /// Stałe elementy nad wierszami, przewijane razem z nimi.
  final List<Widget> header;

  @override
  State<AppearList> createState() => _AppearListState();
}

class _AppearListState extends State<AppearList> {
  bool fresh = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => fresh = false);
  }

  @override
  Widget build(BuildContext context) => _Fresh(
    this,
    child: ListView.builder(
      padding: widget.padding,
      itemCount: widget.header.length + widget.count,
      itemBuilder: (context, i) => i < widget.header.length
          ? widget.header[i]
          : Appear(
              order: i,
              child: widget.item(context, i - widget.header.length),
            ),
    ),
  );
}

/// Kafelek, który lekko ugina się pod palcem.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});
  final Widget child;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool down = false;

  void set(bool value) {
    if (mounted && down != value) setState(() => down = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => set(true),
    onPointerUp: (_) => set(false),
    onPointerCancel: (_) => set(false),
    child: AnimatedScale(
      scale: down && !motionOff(context) ? .96 : 1,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

/// Tekst, który płynnie podmienia się po zmianie (np. kwota do zapłaty).
class ChangingText extends StatelessWidget {
  const ChangingText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motionOff(context) ? Duration.zero : quick,
    transitionBuilder: (child, a) => FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .3),
          end: Offset.zero,
        ).animate(a),
        child: child,
      ),
    ),
    child: Text(text, key: ValueKey(text), style: style),
  );
}

/// Ocena wyskakuje, gdy się pojawi albo zmieni ([of]).
class Pop extends StatelessWidget {
  const Pop({super.key, required this.of, required this.child});
  final Object of;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(of),
    tween: Tween(begin: motionOff(context) ? 1 : 0, end: 1),
    duration: smooth,
    curve: Curves.easeOutBack,
    builder: (_, v, child) => Opacity(
      opacity: v.clamp(0, 1),
      child: Transform.scale(scale: .85 + .15 * v, child: child),
    ),
    child: child,
  );
}

/// Ramka ostrzeżenia pulsuje trzy razy i zostaje w spokoju.
class Pulse extends StatelessWidget {
  const Pulse({
    super.key,
    required this.color,
    required this.child,
    this.radius = 12,
  });
  final Color color;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: motionOff(context) ? 0 : 3),
    duration: motionOff(context)
        ? Duration.zero
        : const Duration(milliseconds: 3600),
    builder: (_, v, child) {
      final wave = (v % 1) < .5 ? (v % 1) * 2 : (1 - v % 1) * 2;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: .4 * wave),
              spreadRadius: 6 * wave,
            ),
          ],
        ),
        child: child,
      );
    },
    child: child,
  );
}

/// Pasek postępu, który dorasta od [from] do [value].
class GrowingBar extends StatelessWidget {
  const GrowingBar(
    this.value, {
    super.key,
    this.from,
    this.height,
    this.color,
    this.radius = BorderRadius.zero,
  });
  final double value;
  final double? from, height;
  final Color? color;
  final BorderRadiusGeometry radius;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: motionOff(context) ? value : from, end: value),
    duration: motionOff(context)
        ? Duration.zero
        : const Duration(milliseconds: 450),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => LinearProgressIndicator(
      value: v,
      minHeight: height,
      color: color,
      borderRadius: radius,
    ),
  );
}
