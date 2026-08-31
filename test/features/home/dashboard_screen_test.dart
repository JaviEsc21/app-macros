import 'package:app_macros/core/models/burn_entry.dart';
import 'package:app_macros/core/models/daily_targets.dart';
import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/core/models/meal_entry.dart';
import 'package:app_macros/features/diary/domain/burn_providers.dart';
import 'package:app_macros/features/diary/domain/diary_providers.dart';
import 'package:app_macros/features/home/presentation/dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_burn_repository.dart';
import '../../helpers/fake_meal_log_repository.dart';

/// Dashboard (pantalla de inicio) conectado a datos reales del diario.
/// Cubre: anillo con metas + gasto, estado vacío y ausencia de metas.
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

  Widget buildScreen({
    FakeMealLogRepository? mealRepository,
    FakeBurnRepository? burnRepository,
  }) {
    return ProviderScope(
      overrides: [
        selectedDateProvider.overrideWith((ref) => today),
        mealLogRepositoryProvider
            .overrideWithValue(mealRepository ?? repo),
        burnLogRepositoryProvider
            .overrideWithValue(burnRepository ?? burnRepo),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: DashboardScreen(),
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

  testWidgets('con metas muestra anillo, macros, comidas y balance con gasto',
      (tester) async {
    _setTallViewport(tester);
    repo.targets = const DailyTargets(
      targetCaloriesKcal: 2000,
      targetProteinG: 100,
      targetCarbsG: 220,
      targetFatG: 73,
      bmrKcal: 1600,
      tdeeKcal: 2000,
    );
    repo.entriesByDate[today] = [
      entry(
        id: '1',
        mealType: MealType.breakfast,
        name: 'Avena',
        kcal: 165,
        protein: 40,
        carbs: 30,
        fat: 10,
      ),
    ];
    burnRepo.burnsByDate[today] = BurnEntry(
      id: 'b-1',
      userId: 'user-123',
      loggedDate: today,
      caloriesKcal: 400,
      source: 'manual',
    );

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    // Anillo: consumido, 'de target kcal' y restantes con gasto integrado.
    // remaining = 2000 − round(165) + 400 = 2235.
    expect(find.text('165'), findsOneWidget);
    expect(find.text('de 2000 kcal'), findsOneWidget);
    expect(find.text('2235 kcal restantes'), findsOneWidget);
    // Barras de macros.
    expect(find.text('40 / 100 g'), findsOneWidget);
    expect(find.text('30 / 220 g'), findsOneWidget);
    expect(find.text('10 / 73 g'), findsOneWidget);
    // Entradas del día visibles.
    expect(find.text('Avena'), findsOneWidget);
    // Botón para agregar alimento presente (acción rápida + botón final).
    expect(find.text('Agregar alimento'), findsNWidgets(1));
  });

  testWidgets('gasto en loading/error muestra placeholder … kcal sin 0 engañoso',
      (tester) async {
    _setTallViewport(tester);
    repo.targets = const DailyTargets(
      targetCaloriesKcal: 2000,
      targetProteinG: 100,
      targetCarbsG: 220,
      targetFatG: 73,
      bmrKcal: 1600,
      tdeeKcal: 2000,
    );
    // Consumido == meta (2000 kcal): si el gasto se tratara como 0 durante el
    // error, el balance daría "0 restantes" (engañoso). Con `failAll` el
    // provider de gasto queda en error → placeholder neutral.
    repo.entriesByDate[today] = [
      entry(
        id: '1',
        mealType: MealType.breakfast,
        name: 'Avena',
        kcal: 2000,
      ),
    ];
    burnRepo.failAll = true;

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    // Gasto desconocido → placeholder neutral en el balance del anillo.
    expect(find.text('… kcal'), findsOneWidget);
    // Sin balance calculado: ni "0 restantes" ni ningún "restantes"/"de más".
    expect(find.text('0 restantes'), findsNothing);
    expect(find.text('0 kcal restantes'), findsNothing);
    expect(find.textContaining(' restantes'), findsNothing);
    expect(find.textContaining('de más'), findsNothing);
  });

  testWidgets('vacío: sin comidas registradas + botón agregar', (tester) async {
    _setTallViewport(tester);
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Sin comidas registradas'), findsOneWidget);
    expect(find.text('Agregar alimento'), findsOneWidget);
  });

  testWidgets('sin metas muestra la invitación al onboarding', (tester) async {
    _setTallViewport(tester);
    repo.entriesByDate[today] = [entry(id: '1', mealType: MealType.snack, kcal: 165)];

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Completa tu onboarding para ver tus metas'), findsOneWidget);
    expect(find.text('kcal consumidas'), findsOneWidget);
    // Consumido del día: 165 kcal.
    expect(find.text('165'), findsOneWidget);
  });
}

/// Hace visible todo el contenido del `SingleChildScrollView` fijando un
/// viewport alto.
void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}
