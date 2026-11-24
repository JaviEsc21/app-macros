import 'package:app_macros/features/garmin/data/garmin_personal_api_service.dart';
import 'package:app_macros/features/garmin/domain/garmin_providers.dart';
import 'package:app_macros/features/garmin/presentation/garmin_connect_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Widget test de la pantalla de Garmin Personal API.
///
/// El servicio se inyecta como implementación fake: no hay red, ni
/// `FlutterSecureStorage`, ni Supabase reales.
class FakeGarminPersonalApiService implements GarminPersonalApiService {
  bool hasKey = false;
  String? savedKey;
  bool failSave = false;
  String saveErrorMessage = 'Garmin rechazó la clave.';

  int syncCount = 0;
  GarminWeightSyncResult syncResult = const GarminWeightSyncResult(
    imported: 0,
    skipped: 0,
    failed: 0,
  );
  bool failSync = false;

  int disconnectCount = 0;

  @override
  Future<bool> hasApiKey() async => hasKey;

  @override
  Future<void> saveApiKey(String apiKey) async {
    if (failSave) throw GarminPersonalApiException(saveErrorMessage);
    savedKey = apiKey;
    hasKey = true;
  }

  @override
  Future<void> disconnect() async {
    disconnectCount++;
    hasKey = false;
  }

  @override
  Future<GarminWeightSyncResult> syncWeight({DateTime? today}) async {
    syncCount++;
    if (failSync) {
      throw const GarminPersonalApiException('No se pudo contactar a Garmin.');
    }
    return syncResult;
  }
}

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
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Sin configurar'), findsOneWidget);
    expect(find.text('Guardar clave'), findsOneWidget);
    expect(find.text('Sincronizar peso'), findsNothing);
    expect(find.text('Eliminar clave guardada'), findsNothing);
  });

  testWidgets('con clave → muestra Sincronizar y Eliminar clave', (
    tester,
  ) async {
    fakeService.hasKey = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Clave configurada'), findsOneWidget);
    expect(find.text('Sincronizar peso'), findsOneWidget);
    expect(find.text('Eliminar clave guardada'), findsOneWidget);
  });

  testWidgets('guardar clave válida la persiste y confirma', (tester) async {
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
    expect(find.text('Sincronizar peso'), findsOneWidget);
  });

  testWidgets('clave rechazada → muestra el error y no la guarda', (
    tester,
  ) async {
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
    expect(find.text('Sincronizar peso'), findsNothing);
  });

  testWidgets('sincronizar muestra el resumen del lote', (tester) async {
    fakeService.hasKey = true;
    fakeService.syncResult = const GarminWeightSyncResult(
      imported: 3,
      skipped: 1,
      failed: 2,
    );

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sincronizar peso'));
    await tester.pumpAndSettle();

    expect(fakeService.syncCount, 1);
    expect(
      find.text(
        'Sincronización terminada: 3 pesajes importados, '
        '1 ignorados por datos incompletos, 2 no se pudieron guardar.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('error al sincronizar → muestra el mensaje de error', (
    tester,
  ) async {
    fakeService.hasKey = true;
    fakeService.failSync = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sincronizar peso'));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo contactar a Garmin.'), findsOneWidget);
  });

  testWidgets('eliminar clave → desconecta y confirma', (tester) async {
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
