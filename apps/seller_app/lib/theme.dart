import 'package:material_ui/material_ui.dart';

ThemeData appTheme() {
  const blue = Color(0xFF00188A);
  final colors = ColorScheme.fromSeed(seedColor: blue).copyWith(
    primary: blue,
    primaryContainer: const Color(0xFFE5EAFF),
    onPrimaryContainer: blue,
    secondaryContainer: const Color(0xFFDCE4FF),
    onSecondaryContainer: blue,
    surface: Colors.white,
    onSurface: const Color(0xFF151F40),
    tertiary: const Color(0xFF894900),
    tertiaryContainer: const Color(0xFFFFC62D),
    onTertiaryContainer: const Color(0xFF151F40),
  );
  final base = ThemeData(colorScheme: colors);
  final radius = BorderRadius.circular(12);
  final border = OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: colors.outline),
  );
  final shape = RoundedRectangleBorder(borderRadius: radius);
  return base.copyWith(
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: colors.tertiaryContainer,
      indicatorShape: shape,
      selectedIconTheme: const IconThemeData(color: blue),
      unselectedIconTheme: const IconThemeData(color: blue),
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      indicatorColor: colors.tertiaryContainer,
    ),
    scaffoldBackgroundColor: const Color(0xFFF4F6FC),
    appBarTheme: const AppBarThemeData(
      backgroundColor: Colors.white,
      foregroundColor: blue,
      centerTitle: false,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: blue,
      ),
    ),
    textTheme: base.textTheme.copyWith(
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(
        fontSize: 16,
        height: 1.4,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: colors.surface,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: blue, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: shape,
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: shape,
      ),
    ),
  );
}
