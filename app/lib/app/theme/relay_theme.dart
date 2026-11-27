import 'package:material_ui/material_ui.dart';

abstract final class RelayPalette {
  static const background = Color(0xFF090909);
  static const surface = Color(0xFF141414);
  static const elevatedSurface = Color(0xFF1B1B1B);
  static const primary = Color(0xFF78C99F);
  static const foreground = Color(0xFFE6E6E7);
  static const mutedForeground = Color(0xFF858990);
  static const border = Color(0xFF2D2D2F);
  static const warning = Color(0xFFD0AD72);
  static const error = Color(0xFFE58D87);
}

final relayDarkTheme = ThemeData(
  useMaterial3: true,
  brightness: Brightness.dark,
  scaffoldBackgroundColor: RelayPalette.background,
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: RelayPalette.primary,
        brightness: Brightness.dark,
      ).copyWith(
        primary: RelayPalette.primary,
        onPrimary: const Color(0xFF102017),
        surface: RelayPalette.surface,
        onSurface: RelayPalette.foreground,
        onSurfaceVariant: RelayPalette.mutedForeground,
        outline: RelayPalette.border,
        error: RelayPalette.error,
      ),
  appBarTheme: const AppBarTheme(
    backgroundColor: RelayPalette.background,
    foregroundColor: RelayPalette.foreground,
    centerTitle: false,
  ),
  dividerColor: RelayPalette.border,
  cardTheme: CardThemeData(
    color: RelayPalette.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: RelayPalette.border),
    ),
  ),
  sliderTheme: SliderThemeData(
    activeTrackColor: RelayPalette.primary,
    inactiveTrackColor: const Color(0xFF283A30),
    thumbColor: RelayPalette.background,
    overlayColor: RelayPalette.primary.withValues(alpha: .12),
    trackHeight: 4,
  ),
);
