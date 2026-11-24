import 'package:app_macros/features/garmin/data/garmin_personal_api_service.dart';
import 'package:app_macros/features/garmin/domain/garmin_providers.dart';
import 'package:app_macros/features/garmin/presentation/garmin_connect_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_garmin_service.dart';

void main() {
  late FakeGarminPersonalApiService fakeService;

  setUp(() {
    fakeService = FakeGarminPersonalApiService();
  });

  Widget buildScreen() {
    return ProviderScope(
      overrides: [
        garminPersonalApiServiceProvider.overrideWithValue(fakeService),
        garminStatusProvider.overrideWith((ref) async => fakeService.hasKey),
      ],
      child: const MaterialApp(home: GarminConnectScreen()),
    );
  }

  testWidgets('sin clave → muestra "Sin configurar" y solo Guardar clave', (
    tester,
  ) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Sin configurar'), findsOneWidget);
    expect(find.text('Guardar clave'), findsOneWidget);
    expect(find.text('Sincronizar calorías'), findsNothing);
    expect(find.text('Eliminar clave guardada'), findsNothing);
  });

  testWidgets('con clave → muestra Sincronizar y Eliminar clave', (
    tester,
  ) async {
    _setTallViewport(tester);
    fakeService.hasKey = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Clave configurada'), findsOneWidget);
    expect(find.text('Sincronizar calorías'), findsOneWidget);
    expect(find.text('Eliminar clave guardada'), findsOneWidget);
  });

  testWidgets('guardar clave válida la persiste y confirma', (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '  mi-clave  ');
    await tester.tap(find.text('Guardar clave'));
    await tester.pumpAndSettle();

    expect(fakeService.savedKey, '  mi-clave  ');
    expect(
      find.text('Clave guardada de forma segura en este dispositivo.'),
      findsOneWidget,
    );
    expect(find.text('Sincronizar calorías'), findsOneWidget);
  });

  testWidgets('clave rechazada → muestra el error y no la guarda', (
    tester,
  ) async {
    _setTallViewport(tester);
    fakeService.failSave = true;
    fakeService.saveErrorMessage = 'Garmin rechazó la clave o el token.';

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'clave-invalida');
    await tester.tap(find.text('Guardar clave'));
    await tester.pumpAndSettle();

    expect(fakeService.savedKey, isNull);
    expect(
      find.text('Garmin rechazó la clave o el token.'),
      findsOneWidget,
    );
    expect(find.text('Sincronizar calorías'), findsNothing);
  });

  testWidgets('sincronizar muestra el resumen del lote', (tester) async {
    _setTallViewport(tester);
    fakeService.hasKey = true;
    fakeService.syncResult = const GarminCaloriesSyncResult(
      imported: 3,
      skipped: 1,
      failed: 2,
    );

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sincronizar calorías'));
    await tester.pumpAndSettle();

    expect(fakeService.syncCount, 1);
    expect(
      find.text(
        'Sincronización terminada: 3 días importados, '
        '1 sin datos en Garmin, 2 no se pudieron guardar.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('error al sincronizar → muestra el mensaje de error', (
    tester,
  ) async {
    _setTallViewport(tester);
    fakeService.hasKey = true;
    fakeService.failSync = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sincronizar calorías'));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo contactar a Garmin.'), findsOneWidget);
  });

  testWidgets('eliminar clave → desconecta y confirma', (tester) async {
    _setTallViewport(tester);
    fakeService.hasKey = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Eliminar clave guardada'));
    await tester.pumpAndSettle();

    expect(fakeService.disconnectCount, 1);
    expect(find.text('Clave eliminada de este dispositivo.'), findsOneWidget);
    expect(find.text('Sin configurar'), findsOneWidget);
  });
}

/// Viewport alto: el mensaje de estado queda al final del ListView.
void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}
