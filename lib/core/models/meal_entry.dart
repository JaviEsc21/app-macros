import 'dish.dart';
import 'food.dart';

/// Tipo de comida del día.
enum MealType {
  breakfast,
  lunch,
  dinner,
  snack;

  /// Etiqueta en español para la UI.
  String get label => switch (this) {
        MealType.breakfast => 'Desayuno',
        MealType.lunch => 'Comida',
        MealType.dinner => 'Cena',
        MealType.snack => 'Snack',
      };

  /// Convierte el string de BD al enum. Por defecto retorna [breakfast]
  /// si llega un valor desconocido (robustez ante cambios de BD).
  static MealType fromDb(String? value) {
    return MealType.values.firstWhere(
      (t) => t.name == value,
      orElse: () => MealType.breakfast,
    );
  }
}

/// Una entrada del diario alimentario (registro en `meal_logs`).
///
/// Contiene un snapshot inmutable de los macros CONSUMIDOS
/// (`logged_*`), más referencias opcionales al alimento o platillo
/// embebidos para mostrar su nombre en la UI.
///
/// Convención del proyecto (R2): `quantity_g = 100 → 1 ración` del platillo.
/// Al registrar un platillo se multiplican sus `total_*` por `quantity_g / 100`.
class MealEntry {
  const MealEntry({
    required this.id,
    required this.mealType,
    required this.quantityG,
    required this.loggedCaloriesKcal,
    required this.loggedProteinG,
    required this.loggedCarbsG,
    required this.loggedFatG,
    required this.loggedDate,
    this.dishId,
    this.foodId,
    this.dish,
    this.food,
  });

  final String id;
  final MealType mealType;
  final String? dishId;
  final String? foodId;
  final double quantityG;
  final double loggedCaloriesKcal;
  final double loggedProteinG;
  final double loggedCarbsG;
  final double loggedFatG;
  final DateTime loggedDate;
  final Dish? dish;
  final Food? food;

  /// Nombre mostrable: platillo si existe, si no el alimento.
  String get name => dish?.name ?? food?.name ?? '';

  /// Cantidad en formato legible.
  ///
  /// Si es un platillo y `quantity_g == 100` → '1 ración'.
  /// Si es un platillo con otra cantidad → 'X.XX raciones'.
  /// Si es un alimento → 'X g'.
  String get formatQuantity {
    if (dishId != null) {
      final factor = quantityG / 100;
      final factorText = _trimDecimal(factor);
      return factor == 1 ? '1 ración' : '$factorText raciones';
    }
    final grams = quantityG == quantityG.roundToDouble()
        ? quantityG.toStringAsFixed(0)
        : quantityG.toStringAsFixed(1);
    return '$grams g';
  }

  /// Formatea un factor de raciones eliminando ceros finales:
  /// 1 → '1', 0.5 → '0.5', 1.25 → '1.25'.
  static String _trimDecimal(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    if ((v * 10) == (v * 10).roundToDouble()) return v.toStringAsFixed(1);
    return v.toStringAsFixed(2);
  }

  MealEntry copyWith({
    String? id,
    MealType? mealType,
    String? dishId,
    String? foodId,
    double? quantityG,
    double? loggedCaloriesKcal,
    double? loggedProteinG,
    double? loggedCarbsG,
    double? loggedFatG,
    DateTime? loggedDate,
    Dish? dish,
    Food? food,
  }) {
    return MealEntry(
      id: id ?? this.id,
      mealType: mealType ?? this.mealType,
      dishId: dishId ?? this.dishId,
      foodId: foodId ?? this.foodId,
      quantityG: quantityG ?? this.quantityG,
      loggedCaloriesKcal: loggedCaloriesKcal ?? this.loggedCaloriesKcal,
      loggedProteinG: loggedProteinG ?? this.loggedProteinG,
      loggedCarbsG: loggedCarbsG ?? this.loggedCarbsG,
      loggedFatG: loggedFatG ?? this.loggedFatG,
      loggedDate: loggedDate ?? this.loggedDate,
      dish: dish ?? this.dish,
      food: food ?? this.food,
    );
  }
}
