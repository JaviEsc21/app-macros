// Esqueleto de test de integración del Flujo C (diario, tarea 4.7-F).
//
// NO se ejecuta con `flutter test` (ese runner solo descubre la carpeta
// `test/`); requiere un dispositivo/emulador y Supabase local:
//
//   1. `supabase start` (con las migraciones aplicadas).
//   2. Configurar ApiConfig.supabaseUrl hacia el host correcto
//      (`http://10.0.2.2:54321` para el emulador Android).
//   3. Ejecutar: `flutter test integration_test -d <device>`
//
// Pendiente de completar los pasos del flujo C (desayuno → avena → 1 ración,
// navegación del diario, etc.) una vez exista un backend de E2E disponible.
import 'package:app_macros/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('el app arranca y muestra la pantalla de login',
      (WidgetTester tester) async {
    app.main();

    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Sin sesión persistida, el router muestra LoginScreen, cuyo botón es
    // "Iniciar sesión".
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });
}