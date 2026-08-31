import 'food.dart';

/// Modelo de platillo/receta del usuario.
class Dish {
  const Dish({
    required this.id,
    required this.userId,
    required this.name,
    this.description,
    this.servings = 1,
    this.totalCaloriesKcal = 0,
    this.totalProteinG = 0,
    this.totalCarbsG = 0,
    this.totalFatG = 0,
    this.totalFiberG = 0,
    this.totalSugarG = 0,
    this.totalSodiumMg = 0,
    this.imageUrl,
    this.isFavorite = false,
    this.ingredients = const [],
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String userId;
  final String name;
  final String? description;
  final int servings;
  final double totalCaloriesKcal;
  final double totalProteinG;
  final double totalCarbsG;
  final double totalFatG;
  final double totalFiberG;
  final double totalSugarG;
  final double totalSodiumMg;
  final String? imageUrl;
  final bool isFavorite;
  final List<DishIngredient> ingredients;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Macros por ración (servings).
  double get caloriesPerServing =>
      servings > 0 ? totalCaloriesKcal / servings : totalCaloriesKcal;
  double get proteinPerServing =>
      servings > 0 ? totalProteinG / servings : totalProteinG;
  double get carbsPerServing =>
      servings > 0 ? totalCarbsG / servings : totalCarbsG;
  double get fatPerServing =>
      servings > 0 ? totalFatG / servings : totalFatG;
}

/// Ingrediente de un platillo con macros calculadas por la BD.
class DishIngredient {
  const DishIngredient({
    required this.id,
    required this.dishId,
    required this.foodId,
    required this.quantityG,
    this.sortOrder = 0,
    this.calcCaloriesKcal = 0,
    this.calcProteinG = 0,
    this.calcCarbsG = 0,
    this.calcFatG = 0,
    this.calcFiberG = 0,
    this.calcSugarG = 0,
    this.calcSodiumMg = 0,
    this.food, // datos del alimento (para mostrar nombre etc.)
    this.createdAt,
  });

  final String id;
  final String dishId;
  final String foodId;
  final double quantityG;
  final int sortOrder;
  final double calcCaloriesKcal;
  final double calcProteinG;
  final double calcCarbsG;
  final double calcFatG;
  final double calcFiberG;
  final double calcSugarG;
  final double calcSodiumMg;
  final Food? food;
  final DateTime? createdAt;
}
