part of 'quick_entry.dart';

extension _Fields on _QuickEntryState {
  void key(String k) {
    final target = secondFocus.hasFocus
        ? second
        : thirdFocus.hasFocus
        ? third
        : value;
    update(() => target.text = typed(target.text, k));
  }

  Widget field(
    TextEditingController controller,
    String label, {
    bool first = false,
  }) => TextField(
    controller: controller,
    focusNode: first
        ? focus
        : controller == third
        ? thirdFocus
        : secondFocus,
    autofocus: first,
    // znak „>” przy izolacji wymaga innej klawiatury
    keyboardType: usesKeypad
        ? TextInputType.none
        : test == Test.insulation
        ? TextInputType.visiblePassword
        : const TextInputType.numberWithOptions(decimal: true),
    showCursor: true,
    inputFormatters: test == Test.insulation ? insulationInput : decimalInput,
    textInputAction: TextInputAction.done,
    style: TextStyle(fontSize: short ? 28 : 44, fontWeight: FontWeight.bold),
    decoration: InputDecoration(
      isDense: short,
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    onChanged: (_) => update(() {}),
    // kursor zostaje w polu na kolejny punkt
    onEditingComplete: () => after(controller),
  );

  /// Pasek pokazujący, jak blisko granicy jest odczyt.
  Widget gauge(double now, double limit) {
    final over = now > limit;
    final color = verdictColor(over ? Verdict.fail : Verdict.ok);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GrowingBar(
          (now / limit).clamp(0.0, 1.0),
          height: 10,
          color: color,
          radius: BorderRadius.circular(5),
        ),
        const SizedBox(height: 4),
        Pop(
          of: over,
          child: Text(
            over
                ? 'za duża · dopuszczalnie ${formatNumber(limit, 3)} Ω'
                : 'mieści się · dopuszczalnie ${formatNumber(limit, 3)} Ω',
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  /// Na komputerze obok wpisywania jest lista punktów.
  Widget entry(BuildContext context, Widget Function() list, Widget pad) {
    if (!isWide(context)) return pad;
    return Row(
      children: [
        SizedBox(width: 360, child: list()),
        const VerticalDivider(width: 1),
        Expanded(child: pad),
      ],
    );
  }
}
