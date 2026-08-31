import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme_mode.dart';

/// Clave bajo la que se persiste el tema en `SharedPreferences`.
const themeModePrefsKey = 'app_theme_mode';

/// Notifier del tema. Arranca en [AppThemeMode.dark] (igual que antes de
/// existir el selector). La preferencia persistida se aplica vía [load]:
/// normalmente `main()` precarga `SharedPreferences` ANTES de `runApp` y la
/// inyecta con un override de [themeModeProvider], de modo que el primer frame
/// ya muestra el tema guardado (sin flash oscuro→claro ni race load vs setTheme).
class ThemeModeNotifier extends StateNotifier<AppThemeMode> {
  ThemeModeNotifier() : super(AppThemeMode.dark);

  /// Aplica la preferencia persistida. Si no hay valor (o está corrupto),
  /// se queda en [AppThemeMode.dark] (decisión de producto).
  void load(SharedPreferences prefs) {
    if (!mounted) return;
    final stored = prefs.getString(themeModePrefsKey);
    state = AppThemeMode.fromName(stored);
  }

  /// Cambia el tema y lo persiste para la próxima sesión.
  Future<void> setTheme(AppThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(themeModePrefsKey, mode.name);
  }
}

/// Tema activo de la app. `app.dart` consume este provider y reacciona con
/// `ref.watch(themeModeProvider)`.
///
/// La carga del valor persistido NO ocurre aquí (añadir un `getInstance().then`
/// introducía el flash/race). `main()` precarga `SharedPreferences` y pasa la
/// instancia vía [themeModeProvider.overrideWith]. El notifier arranca en dark,
/// así que sin override se comporta correctamente por defecto.
final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, AppThemeMode>((ref) {
      return ThemeModeNotifier();
    });
