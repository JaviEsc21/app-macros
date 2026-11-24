import 'package:app_macros/core/models/burn_entry.dart';
import 'package:app_macros/core/models/daily_targets.dart';
import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/core/models/meal_entry.dart';
import 'package:app_macros/features/diary/domain/burn_providers.dart';
import 'package:app_macros/features/diary/domain/diary_providers.dart';
import 'package:app_macros/features/diary/presentation/diary_screen.dart';
import 'package:app_macros/features/garmin/data/garmin_personal_api_service.dart';
import 'package:app_macros/features/garmin/domain/garmin_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_burn_repository.dart';
import '../../helpers/fake_garmin_service.dart';
import '../../helpers/fake_meal_log_repository.dart';

/// Tarea 4.7-E: pantalla del diario (widget) con el repo fake inyectado.
/// Cubre: resumen vs metas, sin metas, las 4 comidas y navegación por fecha.
void main() {
  late FakeMealLogRepository repo;
  late FakeBurnRepository burnRepo;
  late DateTime today;

  MealEntry entry({
    required String id,
    required MealType mealType,
    String name = 'Alimento',
    double kcal = 100,
    double protein = 0,
    double carbs = 0,
    double fat = 0,
  }) =>
      MealEntry(
        id: id,
        mealType: mealType,
        quantityG: 100,
        loggedCaloriesKcal: kcal,
        loggedProteinG: protein,
        loggedCarbsG: carbs,
        loggedFatG: fat,
        loggedDate: today,
        foodId: 'food-$id',
        food: Food(
          id: 'food-$id',
          name: name,
          source: FoodSource.user,
          caloriesKcal: kcal,
        ),
      );

  /// Construye la pantalla fijando la fecha seleccionada a [date] (el
  /// diario pide siempre esa fecha exacta al repo fake).
  Widget buildScreen(
    FakeMealLogRepository repository,
    DateTime date, {
    FakeBurnRepository? burnRepository,
    FakeGarminPersonalApiService? garmin,
  }) {
    return ProviderScope(
      overrides: [
        selectedDateProvider.overrideWith((ref) => date),
        mealLogRepositoryProvider.overrideWithValue(repository),
        // El provider real de burn llamaría a Supabase.instance → fallaría en
        // widget tests. Usamos el fake (sin gastadas por defecto).
        burnLogRepositoryProvider
            .overrideWithValue(burnRepository ?? burnRepo),
        // Sin clave de Garmin por defecto (evita FlutterSecureStorage real).
        garminStatusProvider.overrideWith((ref) async => garmin?.hasKey ?? false),
        if (garmin != null)
          garminPersonalApiServiceProvider.overrideWithValue(garmin),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: DiaryScreen(),
        ),
      ),
    );
  }

  setUp(() {
    final now = DateTime.now();
    today = DateTime(now.year, now.month, now.day);
    repo = FakeMealLogRepository();
    burnRepo = FakeBurnRepository();
  });

  testWidgets('muestra el resumen con metas y text de restantes',
      (tester) async {
    _setTallViewport(tester);
    repo.targets = const DailyTargets(
      targetCaloriesKcal: 2000,
      targetProteinG: 100,
      targetCarbsG: 250,
      targetFatG: 70,
      bmrKcal: 1600,
      tdeeKcal: 2000,
    );
    repo.entriesByDate[today] = [
      entry(
        id: '1',
        mealType: MealType.breakfast,
        kcal: 100,
        protein: 40,
        carbs: 30,
        fat: 10,
      ),
      entry(
        id: '2',
        mealType: MealType.dinner,
        kcal: 65,
        protein: 5,
        carbs: 10,
        fat: 3,
        name: 'Ensalada',
      ),
    ];

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    // Consumido y restante (2000 - round(165)).
    expect(find.text('165'), findsOneWidget);
    expect(find.text(' / 2000 kcal'), findsOneWidget);
    expect(find.text('1835 kcal restantes'), findsOneWidget);
    // Barras de progreso.
    expect(find.text('45/100 g'), findsOneWidget);
    expect(find.text('40/250 g'), findsOneWidget);
    expect(find.text('13/70 g'), findsOneWidget);
  });

  testWidgets('sin metas muestra la invitación al onboarding', (tester) async {
    _setTallViewport(tester);
    repo.entriesByDate[today] = [entry(id: '1', mealType: MealType.snack)];

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    expect(find.text('100'), findsOneWidget);
    expect(find.text('kcal consumidas'), findsOneWidget);
    expect(find.text('Completa tu onboarding para ver tus metas'), findsOneWidget);
  });

  testWidgets('muestra la lista plana de comidas del día (sin secciones)',
      (tester) async {
    _setTallViewport(tester);
    repo.entriesByDate[today] = [
      entry(id: '1', mealType: MealType.breakfast, name: 'Avena'),
      entry(id: '2', mealType: MealType.lunch, name: 'Ensalada'),
      entry(id: '3', mealType: MealType.dinner, name: 'Pollo'),
      entry(id: '4', mealType: MealType.snack, name: 'Yogur'),
    ];

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    // Sin cabeceras por tipo de comida: lista plana estilo hogar.
    expect(find.text('Desayuno'), findsNothing);
    expect(find.text('Comida'), findsNothing);
    expect(find.text('Cena'), findsNothing);
    expect(find.text('Snack'), findsNothing);
    expect(find.text('Comidas del día'), findsOneWidget);
    // Nombres de las entradas resueltos por el repo, todas visibles.
    expect(find.text('Avena'), findsOneWidget);
    expect(find.text('Ensalada'), findsOneWidget);
    expect(find.text('Pollo'), findsOneWidget);
    expect(find.text('Yogur'), findsOneWidget);
    // Un único botón de añadir.
    expect(find.text('Agregar alimento'), findsOneWidget);
  });

  testWidgets('sin entradas muestra el estado vacío amistoso', (tester) async {
    _setTallViewport(tester);
    // Sin registro de comidas para hoy.
    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    expect(find.text('Comidas del día'), findsOneWidget);
    expect(find.text('Sin comidas registradas'), findsOneWidget);
    // Con el botón único de añadir presente.
    expect(find.text('Agregar alimento'), findsOneWidget);
  });

  testWidgets('navega al día anterior y vuelve a hoy (deshabilitado en hoy)',
      (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    // Estado inicial: hoy. 'Hoy' aparece en el botón "ir a hoy" y en el label.
    expect(find.text('Hoy'), findsNWidgets(2));
    expect(sameDay(repo.requestedDates.single, today), isTrue);

    // ← Día anterior.
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();

    final yesterday = DateTime(today.year, today.month, today.day - 1);
    expect(find.text('Ayer'), findsOneWidget);
    // El botón 'Hoy' sigue presente.
    expect(find.text('Hoy'), findsOneWidget);
    expect(repo.requestedDates, hasLength(2));
    expect(sameDay(repo.requestedDates[1], yesterday), isTrue);

    // → Vuelta a hoy (habilitado cuando no es hoy).
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Hoy'), findsNWidgets(2));
    expect(repo.requestedDates, hasLength(3));
    expect(sameDay(repo.requestedDates[2], today), isTrue);

    // En hoy, la flecha derecha queda deshabilitada.
    final nextButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
    );
    expect(nextButton.onPressed, isNull);
  });

  testWidgets('swipe pide confirmación y cancelar no borra (M-B3)',
      (tester) async {
    _setTallViewport(tester);
    repo.entriesByDate[today] = [
      entry(id: '1', mealType: MealType.breakfast, name: 'Avena'),
    ];

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    // Swipe hacia la izquierda → debe aparecer el diálogo de confirmación.
    await tester.drag(find.text('Avena'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(find.text('Eliminar entrada'), findsOneWidget);

    // Cancelar → no se borra y la entrada sigue visible.
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(repo.deleteCount, 0);
    expect(find.text('Avena'), findsOneWidget);
  });

  testWidgets('confirmar el diálogo de swipe sí borra (M-B3)', (tester) async {
    _setTallViewport(tester);
    repo.entriesByDate[today] = [
      entry(id: '1', mealType: MealType.breakfast, name: 'Avena'),
    ];

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Avena'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();

    expect(repo.deleteCount, 1);
  });

  testWidgets('sin gastadas el texto de restantes NO cambia (D8)', (tester) async {
    _setTallViewport(tester);
    repo.targets = const DailyTargets(
      targetCaloriesKcal: 2000,
      targetProteinG: 100,
      targetCarbsG: 250,
      targetFatG: 70,
      bmrKcal: 1600,
      tdeeKcal: 2000,
    );
    repo.entriesByDate[today] = [
      entry(id: '1', mealType: MealType.breakfast, kcal: 165),
    ];

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    // 2000 − round(165) + 0 = 1835 kcal restantes (sin gastadas no cambia).
    expect(find.text('1835 kcal restantes'), findsOneWidget);
    // La tarjeta de resumen muestra el gasto integrado (0 sin registro).
    expect(find.text('Calorías activas: 0 kcal'), findsOneWidget);
  });

  testWidgets('con 400 gastadas: restantes sube y la tarjeta muestra el gasto',
      (tester) async {
    _setTallViewport(tester);
    repo.targets = const DailyTargets(
      targetCaloriesKcal: 2000,
      targetProteinG: 100,
      targetCarbsG: 250,
      targetFatG: 70,
      bmrKcal: 1600,
      tdeeKcal: 2000,
    );
    repo.entriesByDate[today] = [
      entry(id: '1', mealType: MealType.breakfast, kcal: 165),
    ];
    burnRepo.burnsByDate[today] = BurnEntry(
      id: 'b-1',
      userId: 'user-123',
      loggedDate: today,
      caloriesKcal: 400,
      source: 'manual',
    );

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    // 2000 − round(165) + 400 = 2235 kcal restantes.
    expect(find.text('2235 kcal restantes'), findsOneWidget);
    // La tarjeta de resumen integra el gasto del día.
    expect(find.text('Calorías activas: 400 kcal'), findsOneWidget);
    expect(find.text('Calorías activas: 0 kcal'), findsNothing);
  });

  testWidgets('las gastadas evitan el "de más" (consumidas > meta, D8)',
      (tester) async {
    _setTallViewport(tester);
    repo.targets = const DailyTargets(
      targetCaloriesKcal: 2000,
      targetProteinG: 100,
      targetCarbsG: 250,
      targetFatG: 70,
      bmrKcal: 1600,
      tdeeKcal: 2000,
    );
    repo.entriesByDate[today] = [
      entry(id: '1', mealType: MealType.dinner, kcal: 1900),
    ];
    burnRepo.burnsByDate[today] = BurnEntry(
      id: 'b-1',
      userId: 'user-123',
      loggedDate: today,
      caloriesKcal: 600,
      source: 'manual',
    );

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    // Sin gastadas: 2000 − 1900 = 100 de más. Con +600 gastadas pasa a
    // 700 kcal restantes (positivo) → no muestra "de más".
    expect(find.text('700 kcal restantes'), findsOneWidget);
    expect(find.text('kcal de más'), findsNothing);
  });

  // ─── Corrección 1 [REVIEWER]: flujo real añadir/editar/borrar ───

  testWidgets('añadir gasto: diálogo → guardar 450 → upsert y UI actualizada',
      (tester) async {
    _setTallViewport(tester);
    repo.targets = const DailyTargets(
      targetCaloriesKcal: 2000,
      targetProteinG: 100,
      targetCarbsG: 250,
      targetFatG: 70,
      bmrKcal: 1600,
      tdeeKcal: 2000,
    );
    repo.entriesByDate[today] = [
      entry(id: '1', mealType: MealType.breakfast, kcal: 165),
    ];
    // Sin registro inicial → el bloque muestra "Añadir gasto".
    expect(burnRepo.upsertCount, 0);

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    expect(find.text('Calorías activas: 0 kcal'), findsOneWidget);

    // Abrir el diálogo desde el icono de edición de la tarjeta de resumen.
    await tester.tap(find.byTooltip('Editar gasto'));
    await tester.pumpAndSettle();
    expect(find.text('Añadir gasto'), findsOneWidget); // título del diálogo

    // Escribir 450 y guardar.
    await tester.enterText(find.byType(TextFormField), '450');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    // El repo registró exactamente un upsert con 450 kcal para la fecha.
    expect(burnRepo.upsertCount, 1);
    expect(burnRepo.lastUpsertedKcal, 450);
    expect(sameDay(burnRepo.lastUpsertedDate!, today), isTrue);

    // Tras el invalidate, la tarjeta muestra 450 kcal y el balance se
    // actualiza: 2000 − round(165) + 450 = 2285 kcal restantes.
    expect(find.text('Calorías activas: 450 kcal'), findsOneWidget);
    expect(find.text('Calorías activas: 0 kcal'), findsNothing);
    expect(find.text('2285 kcal restantes'), findsOneWidget);
  });

  testWidgets('editar gasto: el diálogo pre-carga el valor actual',
      (tester) async {
    _setTallViewport(tester);
    burnRepo.burnsByDate[today] = BurnEntry(
      id: 'b-1',
      userId: 'user-123',
      loggedDate: today,
      caloriesKcal: 400,
      source: 'manual',
    );

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    // La tarjeta muestra 400 kcal y el icono Editar abre el diálogo.
    expect(find.text('Calorías activas: 400 kcal'), findsOneWidget);
    await tester.tap(find.byTooltip('Editar gasto'));
    await tester.pumpAndSettle();

    // El diálogo pre-carga el valor actual.
    expect(find.text('Editar gasto'), findsOneWidget);
    final field = tester.widget<TextFormField>(find.byType(TextFormField));
    expect(field.controller!.text, '400');
  });

  testWidgets('eliminar gasto: confirmar → delete y vuelve a "Sin actividad"',
      (tester) async {
    _setTallViewport(tester);
    burnRepo.burnsByDate[today] = BurnEntry(
      id: 'b-1',
      userId: 'user-123',
      loggedDate: today,
      caloriesKcal: 400,
      source: 'manual',
    );

    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();
    expect(find.text('Calorías activas: 400 kcal'), findsOneWidget);

    // Icono Eliminar de la tarjeta de resumen.
    await tester.tap(find.byTooltip('Eliminar gasto'));
    await tester.pumpAndSettle();

    // Confirmación "Quitar actividad".
    expect(find.text('Quitar actividad'), findsOneWidget);
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();

    // El repo borró para la fecha y la tarjeta vuelve a 0 gastadas.
    expect(burnRepo.deleteCount, 1);
    expect(find.text('Calorías activas: 0 kcal'), findsOneWidget);
    expect(find.text('Calorías activas: 400 kcal'), findsNothing);
  });

  testWidgets('validación: 450,5 y 15000 muestran error y NO guardan',
      (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    // Caso 1: decimal con coma (no es entero).
    await tester.tap(find.byTooltip('Editar gasto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '450,5');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('Ingresa un número válido'), findsOneWidget);
    expect(burnRepo.upsertCount, 0);
    // El diálogo sigue abierto (no se guardó).
    expect(find.text('Añadir gasto'), findsOneWidget);

    // Cancelar y probar el caso 2: fuera de rango.
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Editar gasto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '15000');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('Debe estar entre 0 y 10000 kcal'), findsOneWidget);
    expect(burnRepo.upsertCount, 0);
  });

  testWidgets('sin clave de Garmin no se muestra el botón de sincronizar',
      (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen(repo, today));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Sincronizar con Garmin'), findsNothing);
  });

  testWidgets('sincronizar con Garmin trae las calorías activas del día',
      (tester) async {
    _setTallViewport(tester);
    final garmin = FakeGarminPersonalApiService()
      ..hasKey = true
      ..syncResult = const GarminCaloriesSyncResult(
        imported: 7,
        skipped: 0,
        failed: 0,
      );
    garmin.onSync = () async {
      await burnRepo.upsertGarmin(caloriesKcal: 520, date: today);
    };

    await tester.pumpWidget(buildScreen(repo, today, garmin: garmin));
    await tester.pumpAndSettle();
    expect(find.text('Calorías activas: 0 kcal'), findsOneWidget);

    await tester.tap(find.byTooltip('Sincronizar con Garmin'));
    await tester.pumpAndSettle();

    expect(garmin.syncCount, 1);
    expect(find.text('Calorías activas: 520 kcal · Garmin'), findsOneWidget);
    expect(
      find.text('Calorías activas actualizadas desde Garmin'),
      findsOneWidget,
    );
  });

  testWidgets('error al sincronizar con Garmin muestra el mensaje',
      (tester) async {
    _setTallViewport(tester);
    final garmin = FakeGarminPersonalApiService()
      ..hasKey = true
      ..failSync = true;

    await tester.pumpWidget(buildScreen(repo, today, garmin: garmin));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Sincronizar con Garmin'));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo contactar a Garmin.'), findsOneWidget);
  });
}

/// Hace visible todo el contenido del `ListView` fijando un viewport alto.
void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;