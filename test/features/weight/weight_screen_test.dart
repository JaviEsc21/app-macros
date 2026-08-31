import 'package:app_macros/core/models/weight_entry.dart';
import 'package:app_macros/features/weight/domain/weight_providers.dart';
import 'package:app_macros/features/weight/presentation/weight_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_supabase_http.dart';
import '../../helpers/fake_weight_repository.dart';

/// Tarea 5.3: pantalla de PESO (widget) con el repo fake inyectado.
///
/// Cubre: peso actual + gráfica + registros, error del historial con
/// "Reintentar", alta manual (con coma decimal y validación) y borrado swipe
/// con confirmación. La suscripción Realtime no se prueba aquí (conectaría un
/// WebSocket inexistente); el `dispose()` limpia sus timers vía
/// `realtime.disconnect()`.
void main() {
  late FakeWeightRepository repo;

  DateTime today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  WeightEntry entry({
    required String id,
    required double weightKg,
    DateTime? day,
    String source = 'manual',
  }) =>
      WeightEntry(
        id: id,
        weightKg: weightKg,
        source: source,
        loggedAt: day ?? today(),
      );

  Widget buildScreen(FakeWeightRepository repository) {
    return ProviderScope(
      overrides: [
        weightRepositoryProvider.overrideWithValue(repository),
      ],
      child: const MaterialApp(home: WeightScreen()),
    );
  }

  // El singleton `Supabase.instance` solo puede inicializarse UNA vez por
  // aislado de tests. El resto de la suite lo usa en `setUpAll`.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // El storage local de Supabase usa SharedPreferences; en tests se usa el
    // mock en memoria (no hay plugin nativo en el runner).
    SharedPreferences.setMockInitialValues({});
    await initializeFakeAppSupabase(
      handler: (request) => fakeJsonResponse('[]', 200, request: request),
    );
  });

  setUp(() {
    repo = FakeWeightRepository();
  });

  testWidgets('muestra peso actual, gráfica y lista de registros',
      (tester) async {
    _setTallViewport(tester);
    final d = today();
    repo.entries = [
      entry(id: 'w-1', weightKg: 80.5, day: d.subtract(const Duration(days: 3))),
      entry(id: 'w-2', weightKg: 79.8, day: d),
    ];

    await tester.pumpWidget(buildScreen(repo));
    await tester.pumpAndSettle();

    // Peso actual (79.8 es el más reciente) en la tarjeta principal.
    expect(find.text('Peso actual'), findsOneWidget);
    // 79.8 kg aparece en la tarjeta y en el tile de la lista.
    expect(find.text('79.8 kg'), findsNWidgets(2));
    // Secciones y registro anterior de la lista.
    expect(find.text('Evolución (últimos 30 días)'), findsOneWidget);
    expect(find.text('Registros'), findsOneWidget);
    expect(find.text('80.5 kg'), findsOneWidget);
    expect(find.text('Sin datos'), findsNothing);
  });

  testWidgets('sin registros muestra las invitaciones vacías', (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen(repo));
    await tester.pumpAndSettle();

    expect(find.text('Aún no registras peso'), findsOneWidget);
    expect(find.text('Sin registros en los últimos 30 días'), findsOneWidget);
  });

  testWidgets('error del historial → "Reintentar" recarga y dibuja la gráfica',
      (tester) async {
    _setTallViewport(tester);
    repo.failHistory = true;
    repo.entries = [entry(id: 'w-1', weightKg: 80.5)];

    await tester.pumpWidget(buildScreen(repo));
    await tester.pumpAndSettle();

    // El peso actual SÍ carga (failHistory no lo afecta) y el historial falla:
    // exactamente UN botón 'Reintentar' (sección de evolución).
    expect(find.text('Peso actual'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
    expect(repo.getLast30DaysCount, 1);

    // Se recupera la red y se reintenta manualmente.
    repo.failHistory = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(repo.getLast30DaysCount, 2);
    expect(find.text('Reintentar'), findsNothing);
    expect(find.text('Sin datos'), findsNothing);
  });

  testWidgets('el diálogo "Añadir peso" valida y guarda (acepta coma como '
    'decimal)', (tester) async {
    _setTallViewport(tester);
    repo.entries = [entry(id: 'w-1', weightKg: 80.5)];

    await tester.pumpWidget(buildScreen(repo));
    await tester.pumpAndSettle();

    // Abre el diálogo desde el FAB.
    await tester.tap(find.text('Añadir peso'));
    await tester.pumpAndSettle();

    expect(find.text('Añadir peso'), findsNWidgets(2)); // FAB + título diálogo
    expect(find.text('Guardar'), findsOneWidget);

    // Peso inválido (0) → mensaje de validación y NO guarda.
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('El peso debe estar entre 20 y 300 kg'), findsOneWidget);
    expect(repo.addManualCount, 0);

    // Peso válido con coma decimal → guarda y cierra.
    await tester.enterText(find.byType(TextFormField), '81,5');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(repo.addManualCount, 1);
    expect(repo.lastAddedWeightKg, 81.5);
    expect(repo.lastAddedWhen, isNotNull);
    expect(find.text('Guardar'), findsNothing); // diálogo cerrado
  });

  testWidgets('swipe pide confirmación y cancelar no borra', (tester) async {
    _setTallViewport(tester);
    repo.entries = [
      entry(
        id: 'w-1',
        weightKg: 80.5,
        day: today().subtract(const Duration(days: 2)), // no es el "actual"
      ),
      entry(id: 'w-2', weightKg: 79.8),
    ];

    await tester.pumpWidget(buildScreen(repo));
    await tester.pumpAndSettle();

    await tester.drag(find.text('80.5 kg'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(find.text('Eliminar registro'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(repo.deleteCount, 0);
    expect(find.text('80.5 kg'), findsOneWidget);
  });

  testWidgets('confirmar el swipe sí borra el registro', (tester) async {
    _setTallViewport(tester);
    repo.entries = [
      entry(
        id: 'w-1',
        weightKg: 80.5,
        day: today().subtract(const Duration(days: 2)), // no es el "actual"
      ),
      entry(id: 'w-2', weightKg: 79.8),
    ];

    await tester.pumpWidget(buildScreen(repo));
    await tester.pumpAndSettle();

    await tester.drag(find.text('80.5 kg'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();

    expect(repo.deleteCount, 1);
    expect(repo.entries.map((e) => e.id), isNot(contains('w-1')));
    expect(find.text('80.5 kg'), findsNothing);
  });
}

/// Viewport alto para que la columna completa (tarjeta + gráfica + lista) sea
/// visible en el widget test.
void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}