import 'package:flutter_test/flutter_test.dart';
import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/core/services/dish_calculator.dart';

/// Alimento de prueba que replica el escenario base de
/// supabase/tests/triggers_test.sql:
/// ración 100g → 200 kcal, 10P/20C/5F/1Fibra/2Azúcar/50Na.
Food _baseFood({double servingSizeG = 100}) {
  return Food(
    id: 'f1',
    name: 'Pollo prueba',
    source: FoodSource.user,
    servingSizeG: servingSizeG,
    caloriesKcal: 200,
    proteinG: 10,
    carbsG: 20,
    fatG: 5,
    fiberG: 1,
    sugarG: 2,
    sodiumMg: 50,
  );
}

void main() {
  group('DishCalculator.round2', () {
    test('redondea a 2 decimales', () {
      expect(DishCalculator.round2(1.234), 1.23);
      expect(DishCalculator.round2(1.235), 1.24);
      expect(DishCalculator.round2(0.0), 0.0);
      expect(DishCalculator.round2(300.0), 300.0);
    });

    test('1.005 comporta según roundToDouble (documentado)',
        () {
      // (1.005 * 100).roundToDouble() => 100.4999... en binario → 100
      // Dart usa "round half away from zero", pero el error de coma flotante
      // hace que 1.005*100 no sea exactamente 100.5, así que cae a 1.00.
      expect(DishCalculator.round2(1.005), 1.00);
      // Igualmente, 1.015*100 = 101.4999... en binario → 1.01 (no 1.02).
      expect(DishCalculator.round2(1.015), 1.01);
    });
  });

  group('DishCalculator.macrosForFood (replica trigger SQL)', () {
    test('100g → iguala los macros base del alimento', () {
      final m = DishCalculator.macrosForFood(food: _baseFood(), grams: 100);
      expect(m.calories, 200);
      expect(m.protein, 10);
      expect(m.carbs, 20);
      expect(m.fat, 5);
      expect(m.fiber, 1);
      expect(m.sugar, 2);
      expect(m.sodium, 50);
    });

    test('×1.5 (150g) → escolado ×1.5 (cross-check triggers_test.sql T1)', () {
      final m = DishCalculator.macrosForFood(food: _baseFood(), grams: 150);
      expect(m.calories, 300);
      expect(m.protein, 15);
      expect(m.carbs, 30);
      expect(m.fat, 7.5);
      expect(m.fiber, 1.5);
      expect(m.sugar, 3);
      expect(m.sodium, 75);
    });

    test('×0.5 (50g) → escalado ×0.5 (cross-check triggers_test.sql)', () {
      final m = DishCalculator.macrosForFood(food: _baseFood(), grams: 50);
      expect(m.calories, 100);
      expect(m.protein, 5.0);
      expect(m.carbs, 10.0);
      expect(m.fat, 2.5);
      expect(m.fiber, 0.5);
      expect(m.sugar, 1.0);
      expect(m.sodium, 25.0);
    });

    test('serving=50g con 100g → ×2', () {
      final food = _baseFood(servingSizeG: 50);
      final m = DishCalculator.macrosForFood(food: food, grams: 100);
      // (100/50) = 2 → calories 400, protein 20...
      expect(m.calories, 400);
      expect(m.protein, 20);
      expect(m.carbs, 40);
      expect(m.fat, 10);
    });

    test('redondea cada macro a 2 decimales', () {
      final food = _baseFood();
      // 133.333g → (133.333/100)*200 = 266.666 → round 266.67
      final m = DishCalculator.macrosForFood(food: food, grams: 133.333);
      expect(m.calories, 266.67);
    });
  });

  group('DishCalculator.sumIngredients', () {
    test('suma de 2 alimentos', () {
      final food = _baseFood();
      final m = DishCalculator.sumIngredients([
        (food: food, grams: 150), // 300 kcal, 15P
        (food: food, grams: 50),  // 100 kcal, 5P
      ]);
      // Total = 400 kcal (cross-check triggers_test.sql T3)
      expect(m.calories, 400);
      expect(m.protein, 20);
      expect(m.carbs, 40);
      expect(m.fat, 10);
      expect(m.fiber, 2);
      expect(m.sugar, 4);
      expect(m.sodium, 100);
    });

    test('lista vacía → todo en cero', () {
      final m = DishCalculator.sumIngredients([]);
      expect(m.calories, 0);
      expect(m.protein, 0);
      expect(m.carbs, 0);
      expect(m.fat, 0);
      expect(m.fiber, 0);
      expect(m.sugar, 0);
      expect(m.sodium, 0);
    });
  });

  group('DishMacroTotals.perServing', () {
    test('servings=2 → mitad redondeada a 2 decimales', () {
      const totals = DishMacroTotals(
        calories: 400,
        protein: 20,
        carbs: 40,
        fat: 10,
        fiber: 2,
        sugar: 4,
        sodium: 100,
      );
      final per = totals.perServing(2);
      expect(per.calories, 200);
      expect(per.protein, 10);
      expect(per.carbs, 20);
      expect(per.fat, 5);
      expect(per.fiber, 1);
      expect(per.sugar, 2);
      expect(per.sodium, 50);
    });

    test('servings<=1 → devuelve el mismo objeto (sin división)', () {
      const totals = DishMacroTotals(calories: 400);
      expect(totals.perServing(1), same(totals));
      expect(totals.perServing(0), same(totals));
    });
  });

  group('Getters de display', () {
    test('formatean a 2 decimales', () {
      const totals = DishMacroTotals(
        calories: 200,
        protein: 10,
        carbs: 20,
        fat: 5,
        fiber: 1,
        sugar: 2,
        sodium: 50,
      );
      expect(totals.caloriesText, '200.00');
      expect(totals.proteinText, '10.00');
      expect(totals.carbsText, '20.00');
      expect(totals.fatText, '5.00');
      expect(totals.fiberText, '1.00');
      expect(totals.sugarText, '2.00');
      expect(totals.sodiumText, '50.00');
    });
  });
}
