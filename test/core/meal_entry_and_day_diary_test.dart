import 'package:flutter_test/flutter_test.dart';
import 'package:app_macros/core/models/day_diary.dart';
import 'package:app_macros/core/models/dish.dart';
import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/core/models/meal_entry.dart';

// DateTime no es const, así que los entries se construyen en runtime.
final date = DateTime(2026, 8, 27);

Food buildFood(String id, String name, {double kcal = 0}) => Food(
      id: id,
      name: name,
      source: FoodSource.user,
      caloriesKcal: kcal,
    );

void main() {
  group('MealType', () {
    test('fromDb mapea los valores de BD', () {
      expect(MealType.fromDb('breakfast'), MealType.breakfast);
      expect(MealType.fromDb('lunch'), MealType.lunch);
      expect(MealType.fromDb('dinner'), MealType.dinner);
      expect(MealType.fromDb('snack'), MealType.snack);
    });

    test('fromDb cae a breakfast con valor desconocido', () {
      expect(MealType.fromDb('brunch'), MealType.breakfast);
      expect(MealType.fromDb(null), MealType.breakfast);
    });

    test('labels en español', () {
      expect(MealType.breakfast.label, 'Desayuno');
      expect(MealType.lunch.label, 'Comida');
      expect(MealType.dinner.label, 'Cena');
      expect(MealType.snack.label, 'Snack');
    });
  });

  group('MealEntry.name', () {
    test('prioriza el platillo sobre el alimento', () {
      final entry = MealEntry(
        id: '1',
        mealType: MealType.lunch,
        quantityG: 100,
        loggedCaloriesKcal: 500,
        loggedProteinG: 30,
        loggedCarbsG: 40,
        loggedFatG: 20,
        loggedDate: date,
        dishId: 'd1',
        foodId: 'f1',
        dish: const Dish(id: 'd1', userId: 'u', name: 'Platillo'),
        food: buildFood('f1', 'Alimento', kcal: 300),
      );
      expect(entry.name, 'Platillo');
    });

    test('usa el alimento cuando no hay platillo', () {
      final entry = MealEntry(
        id: '2',
        mealType: MealType.snack,
        quantityG: 100,
        loggedCaloriesKcal: 100,
        loggedProteinG: 0,
        loggedCarbsG: 0,
        loggedFatG: 0,
        loggedDate: date,
        foodId: 'f1',
        food: buildFood('f1', 'Manzana', kcal: 52),
      );
      expect(entry.name, 'Manzana');
    });
  });

  group('MealEntry.formatQuantity', () {
    MealEntry dishEntry(double quantityG) => MealEntry(
          id: '1',
          mealType: MealType.dinner,
          quantityG: quantityG,
          loggedCaloriesKcal: 0,
          loggedProteinG: 0,
          loggedCarbsG: 0,
          loggedFatG: 0,
          loggedDate: date,
          dishId: 'd1',
          dish: const Dish(id: 'd1', userId: 'u', name: 'Pasta'),
        );

    MealEntry foodEntry(double quantityG) => MealEntry(
          id: '2',
          mealType: MealType.breakfast,
          quantityG: quantityG,
          loggedCaloriesKcal: 0,
          loggedProteinG: 0,
          loggedCarbsG: 0,
          loggedFatG: 0,
          loggedDate: date,
          foodId: 'f1',
          food: buildFood('f1', 'Avena', kcal: 370),
        );

    test('platillo con 100g → 1 ración (convención R2)', () {
      expect(dishEntry(100).formatQuantity, '1 ración');
    });

    test('platillo con 50g → 0.5 raciones', () {
      expect(dishEntry(50).formatQuantity, '0.5 raciones');
    });

    test('platillo con 200g → 2 raciones', () {
      expect(dishEntry(200).formatQuantity, '2 raciones');
    });

    test('alimento → gramos', () {
      expect(foodEntry(150).formatQuantity, '150 g');
      expect(foodEntry(57.5).formatQuantity, '57.5 g');
    });
  });

  group('DayDiary', () {
    MealEntry entry(String id, MealType type,
            {double kcal = 100, double p = 10, double c = 20, double g = 30}) =>
        MealEntry(
          id: id,
          mealType: type,
          quantityG: 100,
          loggedCaloriesKcal: kcal,
          loggedProteinG: p,
          loggedCarbsG: c,
          loggedFatG: g,
          loggedDate: date,
          foodId: 'f$id',
          food: buildFood('f$id', 'X'),
        );

    test('suma los totales de kcal y macros (snapshots logged_*)', () {
      final diary = DayDiary(
        date: date,
        entries: [
          entry('1', MealType.breakfast, kcal: 200, p: 20, c: 30, g: 10),
          entry('2', MealType.lunch, kcal: 600, p: 40, c: 50, g: 20),
        ],
      );
      expect(diary.totalCaloriesKcal, 800);
      expect(diary.totalProteinG, 60);
      expect(diary.totalCarbsG, 80);
      expect(diary.totalFatG, 30);
    });

    test('byMealType agrupa por comida manteniendo el orden de inserción', () {
      final diary = DayDiary(
        date: date,
        entries: [
          entry('1', MealType.breakfast),
          entry('2', MealType.dinner),
          entry('3', MealType.breakfast),
          entry('4', MealType.snack),
        ],
      );
      final groups = diary.byMealType;
      expect(groups[MealType.breakfast]!.length, 2);
      expect(groups[MealType.dinner]!.length, 1);
      expect(groups[MealType.snack]!.length, 1);
      expect(groups[MealType.lunch]!.isEmpty, isTrue);
      // El orden de inserción se conserva dentro de cada grupo.
      expect(groups[MealType.breakfast]!.map((e) => e.id), ['1', '3']);
    });
  });
}
