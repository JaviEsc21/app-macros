import 'package:app_macros/features/settings/domain/app_theme_mode.dart';
import 'package:app_macros/features/settings/domain/theme_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tests unitarios del tema: default, persistencia y carga desde prefs.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppThemeMode.fromName', () {
    test('null → dark', () {
      expect(AppThemeMode.fromName(null), AppThemeMode.dark);
    });
    test("'light' → light", () {
      expect(AppThemeMode.fromName('light'), AppThemeMode.light);
    });
    test("'x' (corrupto) → dark", () {
      expect(AppThemeMode.fromName('x'), AppThemeMode.dark);
    });
    test("'system' → system", () {
      expect(AppThemeMode.fromName('system'), AppThemeMode.system);
    });
  });

  group('themeModeProvider', () {
    test('default dark sin preferencia guardada', () {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(themeModeProvider), AppThemeMode.dark);
    });

    test('setTheme persiste el valor en SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container
          .read(themeModeProvider.notifier)
          .setTheme(AppThemeMode.light);

      expect(container.read(themeModeProvider), AppThemeMode.light);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_theme_mode'), 'light');
    });

    test('carga desde prefs inicial "light" → arranca en claro', () async {
      SharedPreferences.setMockInitialValues({'app_theme_mode': 'light'});
      final prefs = await SharedPreferences.getInstance();
      final notifier = ThemeModeNotifier();
      notifier.load(prefs);
      expect(notifier.state, AppThemeMode.light);
    });

    test('valor corrupto en prefs → dark (no fallback a system)', () async {
      SharedPreferences.setMockInitialValues({'app_theme_mode': 'xyz'});
      final prefs = await SharedPreferences.getInstance();
      final notifier = ThemeModeNotifier();
      notifier.load(prefs);
      expect(notifier.state, AppThemeMode.dark);
    });

    test('override con prefs cargadas (patrón de main) aplica light al provider',
        () async {
      SharedPreferences.setMockInitialValues({'app_theme_mode': 'light'});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(overrides: [
        themeModeProvider.overrideWith(
          (ref) => ThemeModeNotifier()..load(prefs),
        ),
      ]);
      addTearDown(container.dispose);

      expect(container.read(themeModeProvider), AppThemeMode.light);
    });

    test('setTheme dark también persiste', () async {
      SharedPreferences.setMockInitialValues({'app_theme_mode': 'light'});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container
          .read(themeModeProvider.notifier)
          .setTheme(AppThemeMode.dark);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_theme_mode'), 'dark');
      expect(container.read(themeModeProvider), AppThemeMode.dark);
    });
  });
}
