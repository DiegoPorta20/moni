import 'package:flutter/material.dart';

const _seed = Color(0xFF0E9F6E);
const _font = 'Inter';

const incomeColor = Color(0xFF16A34A);
const expenseColor = Color(0xFFE5484D);

/// Escala de texto compacta. Inter es más ancha que Roboto, así que los
/// tamaños van uno o dos puntos por debajo de los de Material 3.
TextTheme _textTheme(TextTheme base) {
  TextStyle? s(TextStyle? style, double size, FontWeight weight,
          {double spacing = 0, double height = 1.3}) =>
      style?.copyWith(
        fontFamily: _font,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: spacing,
        height: height,
      );

  return base.copyWith(
    displaySmall: s(base.displaySmall, 30, FontWeight.w800, spacing: -0.8, height: 1.15),
    headlineLarge: s(base.headlineLarge, 26, FontWeight.w800, spacing: -0.8, height: 1.15),
    headlineMedium: s(base.headlineMedium, 22, FontWeight.w700, spacing: -0.5, height: 1.2),
    headlineSmall: s(base.headlineSmall, 19, FontWeight.w700, spacing: -0.4, height: 1.25),
    titleLarge: s(base.titleLarge, 17, FontWeight.w700, spacing: -0.3),
    titleMedium: s(base.titleMedium, 15, FontWeight.w600, spacing: -0.2),
    titleSmall: s(base.titleSmall, 13.5, FontWeight.w600, spacing: -0.1),
    bodyLarge: s(base.bodyLarge, 14.5, FontWeight.w400, spacing: -0.1, height: 1.4),
    bodyMedium: s(base.bodyMedium, 13.5, FontWeight.w400, spacing: -0.1, height: 1.4),
    bodySmall: s(base.bodySmall, 12, FontWeight.w400, height: 1.35),
    labelLarge: s(base.labelLarge, 13, FontWeight.w600),
    labelMedium: s(base.labelMedium, 12, FontWeight.w500),
    labelSmall: s(base.labelSmall, 10.5, FontWeight.w500, spacing: 0.1),
  );
}

ThemeData buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: _seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: _font,
    visualDensity: VisualDensity.compact,
  );
  final text = _textTheme(base.textTheme);
  final background = isDark ? scheme.surface : const Color(0xFFF5F7F6);
  final cardColor = isDark ? scheme.surfaceContainer : Colors.white;

  return base.copyWith(
    scaffoldBackgroundColor: background,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 52,
      titleTextStyle: text.headlineSmall?.copyWith(color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: cardColor,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 60,
      elevation: 0,
      backgroundColor: cardColor,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      iconTheme: const WidgetStatePropertyAll(IconThemeData(size: 22)),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelSmall?.copyWith(
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant),
      showCheckmark: false,
      labelStyle: text.labelLarge,
      padding: const EdgeInsets.symmetric(horizontal: 4),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      titleTextStyle: text.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600, color: scheme.onSurface),
      subtitleTextStyle: text.bodySmall?.copyWith(color: scheme.outline),
      minLeadingWidth: 0,
      horizontalTitleGap: 12,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      fillColor: isDark
          ? scheme.surfaceContainerHighest.withValues(alpha: 0.5)
          : scheme.surfaceContainerHighest.withValues(alpha: 0.35),
      hintStyle: text.bodyMedium?.copyWith(color: scheme.outline),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        textStyle: WidgetStatePropertyAll(text.labelLarge),
        visualDensity: VisualDensity.compact,
      ),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
      contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        textStyle: text.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: text.labelLarge),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 2,
      extendedTextStyle: text.labelLarge,
      extendedSizeConstraints: const BoxConstraints.tightFor(height: 48),
      extendedPadding: const EdgeInsets.symmetric(horizontal: 18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
