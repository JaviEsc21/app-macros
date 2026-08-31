import 'package:flutter/material.dart';

/// Paleta de colores del tema oscuro (neón sobre negro).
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

/// Acentos de macros para el tema claro (oscurecidos para contraste sobre
/// fondos claros). Mismos significados que [AppColors] pero legibles en claro.
abstract final class LightColors {
  static const Color protein = Color(0xFFC10055);
  static const Color carbs = Color(0xFF8A5700);
  static const Color fat = Color(0xFF6A46C4);
  static const Color fiber = Color(0xFF006D3E);
  static const Color calories = Color(0xFF00697A);
  static const Color error = Color(0xFFBA1A1A);
  static const Color neonGreen = Color(0xFF006D3E);
  static const Color neonCyan = Color(0xFF00697A);
  static const Color neonPink = Color(0xFFC10055);
  static const Color neonPurple = Color(0xFF6A46C4);
  static const Color neonAmber = Color(0xFF8A5700);
}

/// Selecciona el acento de macro correcto según el `Brightness` del tema.
///
/// En temas oscuros devuelve [dark] (el neón original); en temas claros
/// [light] (el equivalente oscurecido de [LightColors]). Uso:
/// `AppMacroColors.macro(context, AppColors.protein, LightColors.protein)`.
abstract final class AppMacroColors {
  static Color macro(BuildContext context, Color dark, Color light) {
    return Theme.of(context).brightness == Brightness.light ? light : dark;
  }

  /// Resuelve un acento de macro (color oscuro/neón) a su equivalente claro
  /// según el `Brightness` del tema. Pensado para widgets "hoja" que reciben
  /// el color por parámetro (p.ej. barras de macros, círculos, iconos): en
  /// temas claros devuelve el color oscurecido de [LightColors]; en oscuros
  /// devuelve el neón original sin cambios.
  static Color resolve(BuildContext context, Color darkColor) {
    if (Theme.of(context).brightness != Brightness.light) return darkColor;
    if (darkColor == AppColors.protein) return LightColors.protein;
    if (darkColor == AppColors.carbs) return LightColors.carbs;
    if (darkColor == AppColors.fat) return LightColors.fat;
    if (darkColor == AppColors.fiber) return LightColors.fiber;
    if (darkColor == AppColors.calories) return LightColors.calories;
    if (darkColor == AppColors.error) return LightColors.error;
    if (darkColor == AppColors.neonGreen) return LightColors.neonGreen;
    if (darkColor == AppColors.neonCyan) return LightColors.neonCyan;
    if (darkColor == AppColors.neonPink) return LightColors.neonPink;
    if (darkColor == AppColors.neonPurple) return LightColors.neonPurple;
    if (darkColor == AppColors.neonAmber) return LightColors.neonAmber;
    return darkColor;
  }
}

class AppTheme {
  AppTheme._();

  /// Tema principal — tema oscuro con neón sobre negro (default de la app).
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

  /// Tema claro seleccionable desde Ajustes. Estructura duplicada de [dark]
  /// (appBar, navigationBar, cards, inputs, botones, sheets, divider, texto)
  /// pero con `brightness: Brightness.light` y la paleta clara del plan.
  static ThemeData get light {
    const surface = Color(0xFFF7F9FB);
    const surfaceLow = Color(0xFFF1F5F8);
    const surfaceContainer = Color(0xFFEBF0F4);
    const surfaceHigh = Color(0xFFE3E9EE);
    const onSurface = Color(0xFF101418);
    const onSurfaceVariant = Color(0xFF5C6368);
    const outline = Color(0xFFB7C0C8);
    const outlineVariant = Color(0xFFCAD2D9);
    const primary = Color(0xFF00697A);

    final colorScheme = const ColorScheme.light(
      primary: primary,
      onPrimary: Color(0xFFFFFFFF),
      primaryContainer: Color(0xFFC5F2F7),
      onPrimaryContainer: Color(0xFF003840),
      secondary: Color(0xFF006A5B),
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFBFF5E4),
      onSecondaryContainer: Color(0xFF00382E),
      tertiary: Color(0xFF6A46C4),
      onTertiary: Color(0xFFFFFFFF),
      tertiaryContainer: Color(0xFFE6DBFF),
      onTertiaryContainer: Color(0xFF25005B),
      error: Color(0xFFBA1A1A),
      onError: Color(0xFFFFFFFF),
      errorContainer: Color(0xFFFFDAD6),
      onErrorContainer: Color(0xFF410002),
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      outline: outline,
      outlineVariant: outlineVariant,
      shadow: Color(0xFF000000),
      scrim: Color(0xFF000000),
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: surfaceLow,
      surfaceContainer: surfaceContainer,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: Color(0xFFD9E0E6),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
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
        backgroundColor: surfaceLow,
        indicatorColor: primary.withValues(alpha: 0.15),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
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
            return IconThemeData(color: primary, size: 24);
          }
          return const IconThemeData(color: onSurfaceVariant, size: 24);
        }),
      ),

      // ─── Cards ───
      cardTheme: CardThemeData(
        elevation: 0,
        color: surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: outline, width: 0.5),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      ),

      // ─── Inputs ───
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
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
          borderSide: const BorderSide(color: Color(0xFFBA1A1A)),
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
          foregroundColor: const Color(0xFFFFFFFF),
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
          backgroundColor: surfaceHigh,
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
        backgroundColor: surface,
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
