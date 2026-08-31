import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import 'off_cache_service.dart';

/// Indica que el alimento está en uso por uno o más platillos y no se puede
/// borrar (la BD tiene `ON DELETE RESTRICT` en `dish_ingredients.food_id`).
class FoodInUseException implements Exception {
  const FoodInUseException(this.foodId);
  final String foodId;

  @override
  String toString() => 'FoodInUseException($foodId)';
}

/// Repositorio unificado para alimentos: CRUD + búsqueda + barcode.
/// Single Source of Truth: Supabase PostgreSQL.
class FoodRepository {
  FoodRepository({
    required SupabaseClient supabase,
    OffCacheService? offCache,
  })  : _supabase = supabase,
        _offCache = offCache ?? OffCacheService(supabase: supabase);

  final SupabaseClient _supabase;
  final OffCacheService _offCache;

  /// Guarda un alimento en Supabase. Retorna el ID generado.
  Future<String> saveFood(Food food) async {
    final result = await _supabase.from('foods').insert({
      'source': food.source.name,
      'external_id': food.externalId,
      'name': food.name,
      'brand': food.brand,
      'serving_size_g': food.servingSizeG,
      'calories_kcal': food.caloriesKcal,
      'protein_g': food.proteinG,
      'carbs_g': food.carbsG,
      'fat_g': food.fatG,
      'fiber_g': food.fiberG,
      'sugar_g': food.sugarG,
      'sodium_mg': food.sodiumMg,
      'image_url': food.imageUrl,
      'user_id': _supabase.auth.currentUser?.id,
    }).select('id').single();

    return result['id'] as String;
  }

  /// Elimina un alimento del usuario.
  /// Si el alimento está en uso por algún platillo, la BD dispara una
  /// violación de FK (`code 23503`, `ON DELETE RESTRICT`) y se lanza
  /// [FoodInUseException].
  Future<void> deleteFood(String foodId) async {
    try {
      await _supabase.from('foods').delete().eq('id', foodId);
    } on PostgrestException catch (e) {
      if (isForeignKeyViolation(e)) {
        throw FoodInUseException(foodId);
      }
      rethrow;
    }
  }

  /// `true` si el error de PostgREST es una violación de llave foránea
  /// (código PostgreSQL `23503`, que `ON DELETE RESTRICT` de
  /// `dish_ingredients.food_id` dispara al borrar un alimento en uso).
  /// Extraído como método estático para poder testearse sin red.
  static bool isForeignKeyViolation(Object error) =>
      error is PostgrestException && error.code == '23503';

  /// Busca un alimento por código de barras (caché + OFF).
  Future<Food?> getFoodByBarcode(String barcode) async {
    return _offCache.getFoodByBarcode(barcode);
  }

  /// Busca alimentos personales + caché OFF.
  /// Usa full-text search en español (to_tsvector + plainto_tsquery).
  Future<List<Food>> searchFoods(String query) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return [];

      // Si la query está vacía, retornar todos los alimentos del usuario
      if (query.trim().isEmpty) {
        return await _getAllFoods(userId);
      }

      // Búsqueda por ILIKE en nombre y marca
      final results = await _supabase
          .from('foods')
          .select()
          .or('user_id.eq.$userId,user_id.is.null')
          .or('name.ilike.%$query%,brand.ilike.%$query%')
          .order('name')
          .limit(20);

      return results.map(_rowToFood).toList();
    } catch (_) {
      // Fallback: búsqueda por ILIKE si full-text falla
      return _searchFoodsFallback(query);
    }
  }

  /// Búsqueda fallback con ILIKE (si full-text search no está disponible).
  Future<List<Food>> _searchFoodsFallback(String query) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return [];

      final results = await _supabase
          .from('foods')
          .select()
          .or('user_id.eq.$userId,user_id.is.null')
          .ilike('name', '%$query%')
          .order('name')
          .limit(20);

      return results.map(_rowToFood).toList();
    } catch (_) {
      return [];
    }
  }

  /// Obtiene todos los alimentos del usuario + caché OFF.
  Future<List<Food>> _getAllFoods(String userId) async {
    try {
      final results = await _supabase
          .from('foods')
          .select()
          .or('user_id.eq.$userId,user_id.is.null')
          .order('name');

      return results.map(_rowToFood).toList();
    } catch (_) {
      return [];
    }
  }

  /// Convierte una fila de Supabase a modelo Food.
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
