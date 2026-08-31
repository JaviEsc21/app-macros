import 'package:app_macros/features/settings/domain/app_theme_mode.dart';
import 'package:app_macros/features/settings/domain/theme_provider.dart';
import 'package:app_macros/features/settings/presentation/widgets/theme_selector_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Selector de tema (hoja modal): 3 opciones en español, activa marcada,
/// tocar una opción aplica el cambio (setTheme) y persiste.
void main() {
  testWidgets('muestra 3 opciones en español con la activa marcada',
      (tester) async {
    SharedPreferences.setMockInitialValues({'app_theme_mode': 'dark'});
    final container = ProviderContainer(
      overrides: [themeModeProvider.overrideWith((ref) => ThemeModeNotifier())],
    );
    addTearDown(() => container.dispose());

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: ThemeSelectorSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tema'), findsOneWidget);
    expect(find.text('Seguir sistema'), findsOneWidget);
    expect(find.text('Claro'), findsOneWidget);
    expect(find.text('Oscuro'), findsOneWidget);

    // La opción activa (dark) aparece con un check.
    final activeOption = find.widgetWithText(ListTile, 'Oscuro');
    expect(activeOption, findsOneWidget);
    expect(
      find.descendant(of: activeOption, matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
  });

  testWidgets('tocar "Claro" llama setTheme, cambia el estado y persiste',
      (tester) async {
    SharedPreferences.setMockInitialValues({'app_theme_mode': 'dark'});
    final container = ProviderContainer(
      overrides: [themeModeProvider.overrideWith((ref) => ThemeModeNotifier())],
    );
    addTearDown(() => container.dispose());

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: ThemeSelectorSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(themeModeProvider), AppThemeMode.dark);

    await tester.tap(find.text('Claro'));
    await tester.pumpAndSettle();

    // setTheme aplicó el cambio de inmediato.
    expect(container.read(themeModeProvider), AppThemeMode.light);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_theme_mode'), 'light');
  });
}
