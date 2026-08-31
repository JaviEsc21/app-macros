import '../models/food.dart';
import '../utils/macro_math.dart' as macro_math;

/// Totales de macros de un platillo (o de una ración).
///
/// Convención del proyecto: `quantity_g = 100 → 1 ración`, es decir, los macros
/// de un alimento se escalan como `(quantity_g / servingSizeG) * macro`, igual
/// que el trigger SQL `calculate_ingredient_macros` (§2.2 del PROJECT_PLAN).
class DishMacroTotals {
  const DishMacroTotals({
    this.calories = 0,
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
    this.fiber = 0,
    this.sugar = 0,
    this.sodium = 0,
  });

  final double calories;
  final double protein;
  final double carbs;
  final double fat;
  final double fiber;
  final double sugar;
  final double sodium;

  /// Divide cada macro por [servings] y redondea a 2 decimales.
  DishMacroTotals perServing(int servings) {
    if (servings <= 1) return this;
    return DishMacroTotals(
      calories: DishCalculator.round2(calories / servings),
      protein: DishCalculator.round2(protein / servings),
      carbs: DishCalculator.round2(carbs / servings),
      fat: DishCalculator.round2(fat / servings),
      fiber: DishCalculator.round2(fiber / servings),
      sugar: DishCalculator.round2(sugar / servings),
      sodium: DishCalculator.round2(sodium / servings),
    );
  }

  // ─── Getters de display formateados ───

  String get caloriesText => calories.toStringAsFixed(2);
  String get proteinText => protein.toStringAsFixed(2);
  String get carbsText => carbs.toStringAsFixed(2);
  String get fatText => fat.toStringAsFixed(2);
  String get fiberText => fiber.toStringAsFixed(2);
  String get sugarText => sugar.toStringAsFixed(2);
  String get sodiumText => sodium.toStringAsFixed(2);
}

/// Calculadora local optimista de macros de platillos.
///
/// Replica EXACTAMENTE el trigger SQL de BD (`(quantity_g / serving_size_g)
/// * macro` con `ROUND` a 2 decimales) para dar feedback instantáneo en la UI.
/// Tras guardar, los totales del servidor (triggers) son la fuente de verdad.
class DishCalculator {
  DishCalculator._();

  /// Redondea a 2 decimales (delega en [macro_math.round2]).
  static double round2(double v) => macro_math.round2(v);

  /// Escala los macros de un alimento a [grams] (replica del trigger SQL).
  static DishMacroTotals macrosForFood({
    required Food food,
    required double grams,
  }) {
    final serving = food.servingSizeG > 0 ? food.servingSizeG : 100.0;
    return DishMacroTotals(
      calories: round2((grams / serving) * food.caloriesKcal),
      protein: round2((grams / serving) * food.proteinG),
      carbs: round2((grams / serving) * food.carbsG),
      fat: round2((grams / serving) * food.fatG),
      fiber: round2((grams / serving) * food.fiberG),
      sugar: round2((grams / serving) * food.sugarG),
      sodium: round2((grams / serving) * food.sodiumMg),
    );
  }

  /// Suma los macros de una lista de alimentos con sus gramos.
  static DishMacroTotals sumIngredients(
    List<({Food food, double grams})> items,
  ) {
    var calories = 0.0;
    var protein = 0.0;
    var carbs = 0.0;
    var fat = 0.0;
    var fiber = 0.0;
    var sugar = 0.0;
    var sodium = 0.0;

    for (final item in items) {
      final m = macrosForFood(food: item.food, grams: item.grams);
      calories += m.calories;
      protein += m.protein;
      carbs += m.carbs;
      fat += m.fat;
      fiber += m.fiber;
      sugar += m.sugar;
      sodium += m.sodium;
    }

    return DishMacroTotals(
      calories: round2(calories),
      protein: round2(protein),
      carbs: round2(carbs),
      fat: round2(fat),
      fiber: round2(fiber),
      sugar: round2(sugar),
      sodium: round2(sodium),
    );
  }
}
