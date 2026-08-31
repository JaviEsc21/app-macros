import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/dish.dart';
import '../../../core/models/food.dart';

/// Repositorio CRUD para platillos e ingredientes.
/// Los triggers de BD calculan los macros automáticamente.
class DishRepository {
  DishRepository({required SupabaseClient supabase})
      : _supabase = supabase;

  final SupabaseClient _supabase;

  // ─── PLATILLOS ───

  /// Obtiene todos los platillos del usuario.
  Future<List<Dish>> getDishes() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final results = await _supabase
          .from('dishes')
          .select()
          .eq('user_id', userId)
          .order('is_favorite', ascending: false)
          .order('name', ascending: true);

      return results.map(_rowToDish).toList();
    } catch (_) {
      return [];
    }
  }

  /// Obtiene un platillo por ID con ingredientes.
  Future<Dish?> getDishById(String dishId) async {
    try {
      final result = await _supabase
          .from('dishes')
          .select('*, dish_ingredients(*, foods(*))')
          .eq('id', dishId)
          .single();

      return _rowToDishWithIngredients(result);
    } catch (_) {
      return null;
    }
  }

  /// Obtiene los platillos que usan un alimento como ingrediente.
  /// Útil para guiar al usuario antes de borrar un alimento en uso
  /// (la BD tiene `ON DELETE RESTRICT` en `dish_ingredients.food_id`).
  Future<List<Dish>> getDishesUsingFood(String foodId) async {
    try {
      // 1) IDs de platillos que referencian el alimento
      final dishIds = await _supabase
          .from('dish_ingredients')
          .select('dish_id')
          .eq('food_id', foodId);

      final ids = dishIds
          .map((r) => r['dish_id'] as String)
          .toSet()
          .toList();
      if (ids.isEmpty) return [];

      // 2) Cargar los platillos por sus IDs
      final results = await _supabase
          .from('dishes')
          .select()
          .inFilter('id', ids)
          .order('name', ascending: true);

      return results.map(_rowToDish).toList();
    } catch (_) {
      return [];
    }
  }

  /// Crea un platillo vacío y retorna su ID.
  Future<String> createDish({
    required String name,
    String? description,
    int servings = 1,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) throw Exception('No autenticado');

    final result = await _supabase.from('dishes').insert({
      'user_id': userId,
      'name': name,
      'description': description,
      'servings': servings,
    }).select('id').single();

    return result['id'] as String;
  }

  /// Actualiza metadatos de un platillo.
  Future<void> updateDish({
    required String dishId,
    String? name,
    String? description,
    int? servings,
    bool? isFavorite,
  }) async {
    final updates = <String, dynamic>{};
    if (name != null) updates['name'] = name;
    if (description != null) updates['description'] = description;
    if (servings != null) updates['servings'] = servings;
    if (isFavorite != null) updates['is_favorite'] = isFavorite;

    if (updates.isNotEmpty) {
      await _supabase.from('dishes').update(updates).eq('id', dishId);
    }
  }

  /// Elimina un platillo y sus ingredientes (CASCADE).
  Future<void> deleteDish(String dishId) async {
    await _supabase.from('dishes').delete().eq('id', dishId);
  }

  /// Toggle favorito.
  Future<void> toggleFavorite(String dishId, bool currentValue) async {
    await _supabase
        .from('dishes')
        .update({'is_favorite': !currentValue}).eq('id', dishId);
  }

  /// Duplica un platillo con todos sus ingredientes.
  Future<String> duplicateDish(String sourceDishId) async {
    final source = await getDishById(sourceDishId);
    if (source == null) throw Exception('Platillo no encontrado');

    final newDishId = await createDish(
      name: '${source.name} (copia)',
      description: source.description,
      servings: source.servings,
    );

    // Copiar ingredientes
    for (final ing in source.ingredients) {
      await addIngredient(
        dishId: newDishId,
        foodId: ing.foodId,
        quantityG: ing.quantityG,
      );
    }

    return newDishId;
  }

  // ─── INGREDIENTES ───

  /// Agrega un ingrediente al platillo. Los macros se calculan por trigger.
  Future<void> addIngredient({
    required String dishId,
    required String foodId,
    required double quantityG,
  }) async {
    await _supabase.from('dish_ingredients').insert({
      'dish_id': dishId,
      'food_id': foodId,
      'quantity_g': quantityG,
    });
  }

  /// Actualiza la cantidad de un ingrediente. Los macros se recalculan por trigger.
  Future<void> updateIngredientQuantity(
      String ingredientId, double quantityG) async {
    await _supabase
        .from('dish_ingredients')
        .update({'quantity_g': quantityG}).eq('id', ingredientId);
  }

  /// Elimina un ingrediente. Los totales se recalculan por trigger.
  Future<void> removeIngredient(String ingredientId) async {
    await _supabase
        .from('dish_ingredients').delete().eq('id', ingredientId);
  }

  // ─── PARSE ───

  Dish _rowToDish(Map<String, dynamic> row) {
    return Dish(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String,
      description: row['description'] as String?,
      servings: row['servings'] as int? ?? 1,
      totalCaloriesKcal:
          (row['total_calories_kcal'] as num?)?.toDouble() ?? 0,
      totalProteinG: (row['total_protein_g'] as num?)?.toDouble() ?? 0,
      totalCarbsG: (row['total_carbs_g'] as num?)?.toDouble() ?? 0,
      totalFatG: (row['total_fat_g'] as num?)?.toDouble() ?? 0,
      totalFiberG: (row['total_fiber_g'] as num?)?.toDouble() ?? 0,
      totalSugarG: (row['total_sugar_g'] as num?)?.toDouble() ?? 0,
      totalSodiumMg: (row['total_sodium_mg'] as num?)?.toDouble() ?? 0,
      imageUrl: row['image_url'] as String?,
      isFavorite: row['is_favorite'] as bool? ?? false,
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'] as String)
          : null,
      updatedAt: row['updated_at'] != null
          ? DateTime.tryParse(row['updated_at'] as String)
          : null,
    );
  }

  Dish _rowToDishWithIngredients(Map<String, dynamic> row) {
    final ingredientsRaw = row['dish_ingredients'] as List? ?? [];
    final ingredients = ingredientsRaw.map((ing) {
      final foodData = ing['foods'] as Map<String, dynamic>?;
      return DishIngredient(
        id: ing['id'] as String,
        dishId: ing['dish_id'] as String,
        foodId: ing['food_id'] as String,
        quantityG: (ing['quantity_g'] as num?)?.toDouble() ?? 0,
        sortOrder: ing['sort_order'] as int? ?? 0,
        calcCaloriesKcal:
            (ing['calc_calories_kcal'] as num?)?.toDouble() ?? 0,
        calcProteinG: (ing['calc_protein_g'] as num?)?.toDouble() ?? 0,
        calcCarbsG: (ing['calc_carbs_g'] as num?)?.toDouble() ?? 0,
        calcFatG: (ing['calc_fat_g'] as num?)?.toDouble() ?? 0,
        calcFiberG: (ing['calc_fiber_g'] as num?)?.toDouble() ?? 0,
        calcSugarG: (ing['calc_sugar_g'] as num?)?.toDouble() ?? 0,
        calcSodiumMg: (ing['calc_sodium_mg'] as num?)?.toDouble() ?? 0,
        food: foodData != null ? _rowToFood(foodData) : null,
      );
    }).toList();

    final dish = _rowToDish(row);
    return Dish(
      id: dish.id,
      userId: dish.userId,
      name: dish.name,
      description: dish.description,
      servings: dish.servings,
      totalCaloriesKcal: dish.totalCaloriesKcal,
      totalProteinG: dish.totalProteinG,
      totalCarbsG: dish.totalCarbsG,
      totalFatG: dish.totalFatG,
      totalFiberG: dish.totalFiberG,
      totalSugarG: dish.totalSugarG,
      totalSodiumMg: dish.totalSodiumMg,
      imageUrl: dish.imageUrl,
      isFavorite: dish.isFavorite,
      ingredients: ingredients,
      createdAt: dish.createdAt,
      updatedAt: dish.updatedAt,
    );
  }

  Food _rowToFood(Map<String, dynamic> row) {
    final sourceStr = row['source'] as String;
    final source = FoodSource.values.firstWhere(
      (s) => s.name == sourceStr,
      orElse: () => FoodSource.user,
    );

    return Food(
      id: row['id'] as String,
      name: row['name'] as String,
      brand: row['brand'] as String?,
      source: source,
      externalId: row['external_id'] as String?,
      servingSizeG: (row['serving_size_g'] as num?)?.toDouble() ?? 100,
      caloriesKcal: (row['calories_kcal'] as num?)?.toDouble() ?? 0,
      proteinG: (row['protein_g'] as num?)?.toDouble() ?? 0,
      carbsG: (row['carbs_g'] as num?)?.toDouble() ?? 0,
      fatG: (row['fat_g'] as num?)?.toDouble() ?? 0,
      fiberG: (row['fiber_g'] as num?)?.toDouble() ?? 0,
      sugarG: (row['sugar_g'] as num?)?.toDouble() ?? 0,
      sodiumMg: (row['sodium_mg'] as num?)?.toDouble() ?? 0,
      imageUrl: row['image_url'] as String?,
      category: row['category'] as String? ?? 'other',
    );
  }
}
