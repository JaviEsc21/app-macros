import 'package:app_macros/core/models/daily_targets.dart';
import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/core/models/meal_entry.dart';
import 'package:app_macros/features/diary/domain/diary_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_meal_log_repository.dart';

/// Tarea 4.7-D: providers del diario (diagrama 4.6).
/// El repo real se sustituye por [FakeMealLogRepository] vía override.
void main() {
  late FakeMealLogRepository repo;
  late ProviderContainer container;

  MealEntry entry(String id, MealType type, {double kcal = 100}) => MealEntry(
        id: id,
        mealType: type,
        quantityG: 100,
        loggedCaloriesKcal: kcal,
        loggedProteinG: 0,
        loggedCarbsG: 0,
        loggedFatG: 0,
        loggedDate: DateTime(2026, 8, 27),
        foodId: 'food-$id',
        food: Food(
          id: 'food-$id',
          name: 'Alimento $id',
          source: FoodSource.user,
          caloriesKcal: kcal,
        ),
      );

  setUp(() {
    repo = FakeMealLogRepository();
    container = ProviderContainer(
      overrides: [
        mealLogRepositoryProvider.overrideWithValue(repo),
      ],
    );
  });

  tearDown(() => container.dispose());

  test('dayDiaryProvider carga las entradas de la fecha seleccionada', () async {
    final date = DateTime(2026, 8, 27);
    container.read(selectedDateProvider.notifier).state = date;
    repo.entriesByDate[date] = [
      entry('1', MealType.breakfast, kcal: 300),
      entry('2', MealType.dinner, kcal: 500),
    ];

    final diary = await container.read(dayDiaryProvider.future);

    expect(diary.date, date);
    expect(diary.entries, hasLength(2));
    expect(diary.totalCaloriesKcal, 800);
    expect(diary.byMealType[MealType.breakfast], hasLength(1));
    expect(diary.byMealType[MealType.dinner], hasLength(1));
    // El repo consultó exactamente la fecha seleccionada.
    expect(repo.requestedDates, [date]);
  });

  test('cambiar la fecha invalida el diario y recarga con la nueva', () async {
    final first = DateTime(2026, 8, 27);
    final second = DateTime(2026, 8, 28);
    repo.entriesByDate[first] = [entry('1', MealType.snack)];
    repo.entriesByDate[second] = [entry('2', MealType.lunch, kcal: 200)];

    container.read(selectedDateProvider.notifier).state = first;
    final diary1 = await container.read(dayDiaryProvider.future);
    expect(diary1.totalCaloriesKcal, 100);

    container.read(selectedDateProvider.notifier).state = second;
    final diary2 = await container.read(dayDiaryProvider.future);

    expect(diary2.totalCaloriesKcal, 200);
    expect(diary2.byMealType[MealType.lunch], hasLength(1));
    expect(repo.requestedDates, [first, second]);
  });

  test('dailyTargetsProvider expone null sin onboarding y metas al existir',
      () async {
    // Sin metas ni llamadas extra al repo de entradas.
    expect(await container.read(dailyTargetsProvider.future), isNull);
    expect(repo.requestedDates, isEmpty);

    // Al existir metas, el provider las expone.
    repo.targets = const DailyTargets(
      targetCaloriesKcal: 2000,
      targetProteinG: 100,
      targetCarbsG: 250,
      targetFatG: 70,
      bmrKcal: 1600,
      tdeeKcal: 2000,
    );
    container.invalidate(dailyTargetsProvider);

    final targets = await container.read(dailyTargetsProvider.future);
    expect(targets, isNotNull);
    expect(targets!.targetCaloriesKcal, 2000);
    expect(targets.targetProteinG, 100);
    expect(repo.requestedDates, isEmpty);
  });
}