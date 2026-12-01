import 'package:material_ui/material_ui.dart';

/// "Paper & ink" tokens. Keep every color / text style used by the UI here.
abstract final class Palette {
  static const background = Color(0xFFFAFAFA);
  static const surface = Color(0xFFFFFFFF);
  static const primary = Color(0xFF18181B);
  static const secondary = Color(0xFF71717A);
  static const hairline = Color(0xFFE4E4E7);

  /// The single focus accent (朱). Selection / focus only.
  static const accent = Color(0xFFE5484D);

  /// Thin dimming outside the focus box.
  static const scrim = Color(0x47000000);
}

abstract final class PaletteText {
  static const headword = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w600,
    height: 1.15,
    color: Palette.primary,
  );
  static const furigana = TextStyle(
    fontSize: 12,
    height: 1.2,
    color: Palette.secondary,
  );
  static const definition = TextStyle(
    fontSize: 14,
    height: 1.35,
    color: Palette.primary,
  );
  static const meta = TextStyle(fontSize: 13, color: Palette.secondary);
  static const kanjiGlyph = TextStyle(
    fontSize: 36,
    height: 1.1,
    fontWeight: FontWeight.w500,
    color: Palette.primary,
  );
}

const pillBorder = BorderSide(color: Palette.hairline);

ThemeData inkTheme() => ThemeData(
  brightness: Brightness.light,
  scaffoldBackgroundColor: Palette.background,
  colorScheme: const ColorScheme.light(
    primary: Palette.primary,
    onPrimary: Palette.surface,
    secondary: Palette.accent,
    surface: Palette.surface,
    onSurface: Palette.primary,
    outline: Palette.hairline,
    error: Palette.accent,
  ),
  dividerTheme: const DividerThemeData(color: Palette.hairline, thickness: 1),
  appBarTheme: const AppBarTheme(
    backgroundColor: Palette.background,
    foregroundColor: Palette.primary,
    elevation: 0,
    scrolledUnderElevation: 0,
  ),
);
