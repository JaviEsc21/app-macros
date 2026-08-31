import 'package:app_macros/features/garmin/data/garmin_oauth_service.dart';
import 'package:app_macros/features/garmin/domain/garmin_connection_state.dart';
import 'package:app_macros/features/garmin/domain/garmin_providers.dart';
import 'package:app_macros/features/garmin/presentation/garmin_connect_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tarea 5.4: widget test de la pantalla de conexión Garmin.
///
/// Verifica la tabla de estados (Desconectado → botón Conectar; Conectado →
/// botón Desconectar; Error → mensaje) con los providers sobreescritos.
///
/// El flujo real de deep link (app_links / navegador) NO se prueba aquí: no se
/// puede simular el navegador ni el plugin en tests unitarios.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late GarminOAuthService fakeService;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    fakeService = GarminOAuthService(testUserId: 'user-1');
  });

  Widget buildScreen({
    required Object? statusOverride,
    GarminConnectionState? connectionState,
  }) {
    final overrides = <Override>[
      garminOAuthServiceProvider.overrideWithValue(fakeService),
      garminStatusProvider.overrideWith((ref) async => statusOverride == true),
      if (connectionState != null)
        garminConnectionStateProvider.overrideWith(
          (ref) => connectionState,
        ),
    ];
    return ProviderScope(
      overrides: overrides,
      child: const MaterialApp(home: GarminConnectScreen()),
    );
  }

  testWidgets('desconectado → muestra botón "Conectar con Garmin"',
      (tester) async {
    await tester.pumpWidget(buildScreen(statusOverride: false));
    await tester.pumpAndSettle();

    expect(find.text('Desconectado'), findsOneWidget);
    expect(find.text('Conectar con Garmin'), findsOneWidget);
    expect(find.text('Desconectar'), findsNothing);
  });

  testWidgets('conectado → muestra botón "Desconectar"', (tester) async {
    await tester.pumpWidget(buildScreen(statusOverride: true));
    await tester.pumpAndSettle();

    expect(find.text('Conectado'), findsOneWidget);
    expect(find.text('Desconectar'), findsOneWidget);
    expect(find.text('Conectar con Garmin'), findsNothing);
  });

  testWidgets('error → muestra el mensaje de error', (tester) async {
    await tester.pumpWidget(buildScreen(
      statusOverride: false,
      connectionState: const GarminConnectionError(
          'No se pudo contactar con Garmin. Reintenta más tarde.'),
    ));
    await tester.pumpAndSettle();

    expect(
      find.text('No se pudo contactar con Garmin. Reintenta más tarde.'),
      findsOneWidget,
    );
    // Aunque haya error, se puede reintentar la conexión.
    expect(find.text('Conectar con Garmin'), findsOneWidget);
  });

  testWidgets('conectando → muestra "Conectando..." en el botón',
      (tester) async {
    await tester.pumpWidget(buildScreen(
      statusOverride: false,
      connectionState: const GarminConnectionConnecting(),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Conectando...'), findsOneWidget);
  });
}
