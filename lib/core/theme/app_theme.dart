import 'package:flutter/material.dart';

/// Paleta de colores — tema oscuro con neón sobre negro.
class AppColors {
  AppColors._();

  // ─── Macros (neón vibrantes) ───
  static const Color protein = Color(0xFFFF2D78);   // Rosa neón
  static const Color carbs = Color(0xFFFFAB00);     // Ámbar brillante
  static const Color fat = Color(0xFFB388FF);       // Violeta neón
  static const Color fiber = Color(0xFF69F0AE);     // Verde neón
  static const Color calories = Color(0xFF00E5FF);  // Cyan brillante
  static const Color error = Color(0xFFFF6B6B);     // Rojo neón

  // ─── Neon accents ───
  static const Color neonGreen = Color(0xFF00E676);
  static const Color neonCyan = Color(0xFF00E5FF);
  static const Color neonPink = Color(0xFFFF2D78);
  static const Color neonPurple = Color(0xFFB388FF);
  static const Color neonAmber = Color(0xFFFFAB00);
}

class AppTheme {
  AppTheme._();

  /// Tema principal — NEGRO con neón. Siempre oscuro.
  static ThemeData get dark {
    const surface = Color(0xFF0A0A0A);
    const surfaceCard = Color(0xFF141414);
    const surfaceElevated = Color(0xFF1A1A1A);
    const onSurface = Color(0xFFF5F5F5);
    const onSurfaceVariant = Color(0xFF9E9E9E);
    const outline = Color(0xFF2A2A2A);
    const outlineVariant = Color(0xFF1E1E1E);
    const primary = AppColors.neonCyan;

    final colorScheme = const ColorScheme.dark(
      primary: primary,
      onPrimary: Color(0xFF00363A),
      primaryContainer: Color(0xFF004D52),
      onPrimaryContainer: Color(0xFF97F0FF),
      secondary: Color(0xFF4ECDC4),
      onSecondary: Color(0xFF003731),
      secondaryContainer: Color(0xFF005048),
      onSecondaryContainer: Color(0xFF70F8ED),
      tertiary: AppColors.neonPurple,
      onTertiary: Color(0xFF1A0033),
      tertiaryContainer: Color(0xFF2D0055),
      onTertiaryContainer: Color(0xFFE8DAFF),
      error: Color(0xFFFF6B6B),
      onError: Color(0xFF3B0000),
      errorContainer: Color(0xFF5C0006),
      onErrorContainer: Color(0xFFFFDAD6),
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      outline: outline,
      outlineVariant: outlineVariant,
      shadow: Color(0xFF000000),
      scrim: Color(0xFF000000),
      surfaceContainerLowest: Color(0xFF050505),
      surfaceContainerLow: surface,
      surfaceContainer: surfaceCard,
      surfaceContainerHigh: surfaceElevated,
      surfaceContainerHighest: Color(0xFF222222),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: surface,

      // ─── AppBar ───
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: onSurface,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: onSurface,
          letterSpacing: 0.5,
        ),
      ),

      // ─── Bottom Navigation ───
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 70,
        backgroundColor: const Color(0xFF0D0D0D),
        indicatorColor: primary.withValues(alpha: 0.15),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: primary,
            );
          }
          return const TextStyle(
            fontSize: 12,
            color: onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: primary, size: 24);
          }
          return const IconThemeData(color: onSurfaceVariant, size: 24);
        }),
      ),

      // ─── Cards ───
      cardTheme: CardThemeData(
        elevation: 0,
        color: surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: outline, width: 0.5),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      ),

      // ─── Inputs ───
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceElevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFFF6B6B)),
        ),
        labelStyle: const TextStyle(color: onSurfaceVariant),
        hintStyle: const TextStyle(color: onSurfaceVariant),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),

      // ─── Buttons ───
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: const Color(0xFF00363A),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: surfaceElevated,
          foregroundColor: onSurface,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: outline),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: onSurface,
          side: const BorderSide(color: outline),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
        ),
      ),

      // ─── Bottom Sheet ───
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),

      // ─── Divider ───
      dividerTheme: const DividerThemeData(
        color: outline,
        thickness: 0.5,
      ),

      // ─── Text ───
      textTheme: const TextTheme(
        headlineLarge: TextStyle(color: onSurface, fontWeight: FontWeight.w700),
        headlineMedium: TextStyle(color: onSurface, fontWeight: FontWeight.w700),
        headlineSmall: TextStyle(color: onSurface, fontWeight: FontWeight.w700),
        titleLarge: TextStyle(color: onSurface, fontWeight: FontWeight.w600),
        titleMedium: TextStyle(color: onSurface, fontWeight: FontWeight.w600),
        titleSmall: TextStyle(color: onSurface, fontWeight: FontWeight.w600),
        bodyLarge: TextStyle(color: onSurface),
        bodyMedium: TextStyle(color: onSurface),
        bodySmall: TextStyle(color: onSurfaceVariant),
        labelLarge: TextStyle(color: onSurface, fontWeight: FontWeight.w600),
        labelMedium: TextStyle(color: onSurfaceVariant),
        labelSmall: TextStyle(color: onSurfaceVariant),
      ),
    );
  }
}
