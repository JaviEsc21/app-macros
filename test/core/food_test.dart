import 'package:app_macros/core/models/food.dart';
import 'package:app_macros/core/services/dish_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mejora M-B1: los métodos de escalado de [Food] (caloriesFor, etc.) deben
/// redondear igual que [DishCalculator.macrosForFood] (réplica del trigger
/// SQL `calculate_ingredient_macros`, ROUND a 2 decimales) para que el
/// preview por gramos y el resumen de platillo nunca difieran en el 2º decimal.
void main() {
  Food buildFood({
    double serving = 100,
    double kcal = 100,
    double protein = 10,
    double carbs = 20,
    double fat = 5,
  }) =>
      Food(
        id: 'f1',
        name: 'Test',
        source: FoodSource.user,
        servingSizeG: serving,
        caloriesKcal: kcal,
        proteinG: protein,
        carbsG: carbs,
        fatG: fat,
      );

  test('escala por gramos y redondea a 2 decimales', () {
    final food = buildFood(kcal: 10.125, protein: 3.125);
    expect(food.caloriesFor(100).toStringAsFixed(2), '10.13');
    expect(food.proteinFor(100).toStringAsFixed(2), '3.13');
    expect(food.caloriesFor(200).toStringAsFixed(2), '20.25');
  });

  test('coincide exactamente con DishCalculator.macrosForFood (M-B1)', () {
    final food =
        buildFood(serving: 50, kcal: 250, protein: 20, carbs: 30, fat: 9);
    const grams = 37.5;

    final viaFood = food.caloriesFor(grams);
    final viaCalc = DishCalculator.macrosForFood(food: food, grams: grams);

    expect(viaFood, viaCalc.calories);
    expect(food.proteinFor(grams), viaCalc.protein);
    expect(food.carbsFor(grams), viaCalc.carbs);
    expect(food.fatFor(grams), viaCalc.fat);
  });
}