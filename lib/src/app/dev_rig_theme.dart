import 'package:flutter/material.dart';

/// Optional ready-made themes for Dev Rig screens.
abstract final class DevRigTheme {
  static ThemeData light() => _theme(Brightness.light);
  static ThemeData dark() => _theme(Brightness.dark);
  static ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xff4c6fff),
      brightness: brightness,
      // The generated greys are pinkish next to these blue surfaces.
      surface: dark ? const Color(0xff10141d) : const Color(0xfff7f8fc),
      surfaceContainerLowest: dark
          ? const Color(0xff0c1018)
          : const Color(0xffffffff),
      surfaceContainerLow: dark
          ? const Color(0xff161b26)
          : const Color(0xfff1f3f9),
      surfaceContainer: dark
          ? const Color(0xff1a202c)
          : const Color(0xffebeef6),
      surfaceContainerHigh: dark
          ? const Color(0xff212835)
          : const Color(0xffe6e9f2),
      surfaceContainerHighest: dark
          ? const Color(0xff2b3341)
          : const Color(0xffe0e4ee),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.compact,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontFamily: 'Roboto',
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: .5),
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 350),
      ),
    );
  }
}
