import 'package:flutter/material.dart';

import 'package:obwod/core/ui/motion.dart';

/// Kolory jednego motywu.
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.name,
    required this.brightness,
    required this.background,
    required this.card,
    required this.text,
    required this.muted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.primary,
    required this.onPrimary,
    required this.bar,
    this.cardBorder = Colors.transparent,
  });
  final String name;
  final Brightness brightness;
  final Color background, card, text, muted, line;
  final Color accent, onAccent, primary, onPrimary, bar, cardBorder;

  static Palette of(BuildContext context) =>
      Theme.of(context).extension<Palette>() ?? palettes['warsztat']!;

  @override
  Palette copyWith() => this;
  @override
  Palette lerp(Palette? other, double t) => t < .5 ? this : other ?? this;
}

const palettes = <String, Palette>{
  'warsztat': Palette(
    name: 'Warsztat',
    brightness: Brightness.light,
    background: Color(0xFFF4F5F3),
    card: Color(0xFFFFFFFF),
    text: Color(0xFF17191C),
    muted: Color(0xFF50575F),
    line: Color(0xFFC9CDD2),
    accent: Color(0xFFFFC53D),
    onAccent: Color(0xFF17191C),
    primary: Color(0xFF1F5AA6),
    onPrimary: Color(0xFFFFFFFF),
    bar: Color(0xFF17191C),
  ),
  'noc': Palette(
    name: 'Noc',
    brightness: Brightness.dark,
    background: Color(0xFF101214),
    card: Color(0xFF1C2024),
    text: Color(0xFFF2F3F4),
    muted: Color(0xFFB9C0C8),
    line: Color(0xFF49525B),
    accent: Color(0xFFFFC53D),
    onAccent: Color(0xFF17191C),
    primary: Color(0xFF8DBBF5),
    onPrimary: Color(0xFF0D1A2B),
    bar: Color(0xFF1C2024),
  ),
  'slonce': Palette(
    name: 'Słońce (kontrast)',
    brightness: Brightness.light,
    background: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    text: Color(0xFF000000),
    muted: Color(0xFF222222),
    line: Color(0xFF000000),
    accent: Color(0xFFFFD000),
    onAccent: Color(0xFF000000),
    primary: Color(0xFF003C8F),
    onPrimary: Color(0xFFFFFFFF),
    bar: Color(0xFF000000),
    cardBorder: Color(0xFF000000),
  ),
  'oled': Palette(
    name: 'Czarny OLED',
    brightness: Brightness.dark,
    background: Color(0xFF000000),
    card: Color(0xFF0F0F12),
    text: Color(0xFFFFFFFF),
    muted: Color(0xFFB5B5BD),
    line: Color(0xFF3A3A42),
    accent: Color(0xFF4ADE80),
    onAccent: Color(0xFF04210F),
    primary: Color(0xFF7DD3FC),
    onPrimary: Color(0xFF04222F),
    bar: Color(0xFF0F0F12),
    cardBorder: Color(0xFF26262C),
  ),
  'miedz': Palette(
    name: 'Miedź',
    brightness: Brightness.dark,
    background: Color(0xFF17120F),
    card: Color(0xFF261E18),
    text: Color(0xFFF6EDE6),
    muted: Color(0xFFCBBAAE),
    line: Color(0xFF5A4638),
    accent: Color(0xFFE8935A),
    onAccent: Color(0xFF231005),
    primary: Color(0xFFF4C4A0),
    onPrimary: Color(0xFF2A1508),
    bar: Color(0xFF261E18),
  ),
  'las': Palette(
    name: 'Las',
    brightness: Brightness.light,
    background: Color(0xFFEDF3ED),
    card: Color(0xFFFFFFFF),
    text: Color(0xFF14241A),
    muted: Color(0xFF46584C),
    line: Color(0xFFBCCDC0),
    accent: Color(0xFFC8E05A),
    onAccent: Color(0xFF17240A),
    primary: Color(0xFF1E6B45),
    onPrimary: Color(0xFFFFFFFF),
    bar: Color(0xFF14241A),
  ),
};

/// Ustawienia wyglądu, zapisane w bazie pod kluczem `theme`.
class Look {
  const Look({
    this.theme = 'warsztat',
    this.system = false,
    this.big = true,
    this.largeText = false,
    this.compact = false,
    this.motion = true,
  });
  final String theme;

  /// Jasny lub ciemny według systemu.
  final bool system;
  final bool big, largeText, compact, motion;

  Look copyWith({
    String? theme,
    bool? system,
    bool? big,
    bool? largeText,
    bool? compact,
    bool? motion,
  }) => Look(
    theme: theme ?? this.theme,
    system: system ?? this.system,
    big: big ?? this.big,
    largeText: largeText ?? this.largeText,
    compact: compact ?? this.compact,
    motion: motion ?? this.motion,
  );

  /// Rozumie też dawne wartości `light`, `dark` i `system`.
  static Look decode(String value) {
    switch (value) {
      case '' || 'system':
        return const Look(system: true);
      case 'light':
        return const Look();
      case 'dark':
        return const Look(theme: 'noc');
    }
    final parts = value.split(',');
    final flags = parts.length > 1 ? parts[1] : '';
    return Look(
      theme: palettes.containsKey(parts[0]) ? parts[0] : 'warsztat',
      system: flags.contains('s'),
      big: flags.contains('b'),
      largeText: flags.contains('t'),
      compact: flags.contains('c'),
      // zapisany brak animacji, żeby dawne ustawienia je włączały
      motion: !flags.contains('n'),
    );
  }

  String encode() =>
      '$theme,${system ? 's' : ''}${big ? 'b' : ''}'
      '${largeText ? 't' : ''}${compact ? 'c' : ''}${motion ? '' : 'n'}';

  /// Motyw dla jasnego albo ciemnego trybu systemu.
  Palette palette(Brightness brightness) {
    final chosen = palettes[theme]!;
    if (!system || chosen.brightness == brightness) return chosen;
    return palettes[brightness == Brightness.dark ? 'noc' : 'warsztat']!;
  }
}

ThemeData obwodTheme(Palette p, Look look) {
  final dark = p.brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.primary,
        brightness: p.brightness,
      ).copyWith(
        primary: p.primary,
        onPrimary: p.onPrimary,
        surface: p.background,
        onSurface: p.text,
        onSurfaceVariant: p.muted,
        outline: p.line,
        outlineVariant: p.line,
        surfaceContainerLowest: p.card,
        surfaceContainerLow: p.card,
        surfaceContainer: p.card,
        surfaceContainerHigh: p.card,
        surfaceContainerHighest: dark
            ? Color.lerp(p.card, p.text, .1)
            : Color.lerp(p.card, p.text, .06),
      );
  final height = look.big ? 52.0 : 42.0;
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  final button = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(64, height)),
    shape: WidgetStatePropertyAll(rounded),
  );
  OutlineInputBorder input(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );
  return ThemeData(
    colorScheme: scheme,
    extensions: [p],
    scaffoldBackgroundColor: p.background,
    fontFamily: 'DejaVu',
    visualDensity: look.compact
        ? const VisualDensity(vertical: -2)
        : VisualDensity.standard,
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      foregroundColor: p.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        color: p.text,
        fontFamily: 'DejaVu',
        fontSize: 21,
        fontWeight: FontWeight.bold,
      ),
    ),
    cardTheme: CardThemeData(
      color: p.card,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: p.cardBorder,
          width: p.cardBorder == Colors.black ? 2 : 1,
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.background,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.line),
      ),
      titleTextStyle: TextStyle(
        color: p.text,
        fontFamily: 'DejaVu',
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.background,
      modalBackgroundColor: p.background,
      surfaceTintColor: Colors.transparent,
      showDragHandle: false,
      constraints: const BoxConstraints(maxWidth: 640),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        side: BorderSide(color: p.line),
      ),
    ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: const SoftTransitions(),
      },
    ),
    listTileTheme: ListTileThemeData(dense: look.compact),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
    ),
    chipTheme: const ChipThemeData(shape: StadiumBorder()),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      border: input(p.line),
      enabledBorder: input(p.line),
      focusedBorder: input(p.primary, 2),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.card,
      indicatorColor: p.primary,
      height: look.big ? 72 : 64,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? p.onPrimary : p.muted,
        ),
      ),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 11, fontFamily: 'DejaVu', color: p.text),
      ),
    ),
  );
}
