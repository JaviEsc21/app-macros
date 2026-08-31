import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/food.dart';
import 'fatsecret_client.dart';

/// Servicio de búsqueda unificada de alimentos con debounce.
/// Fuentes:
/// 1. Alimentos personales (user_id = auth.uid())
/// 2. Caché OFF global (user_id IS NULL)
/// 3. FatSecret API (ingredientes crudos, frutas, carnes)
class FoodSearchService {
  FoodSearchService({
    SupabaseClient? supabase,
    FatSecretClient? fatSecretClient,
  })  : _supabase = supabase ?? Supabase.instance.client,
        _fatSecretClient = fatSecretClient;

  final SupabaseClient _supabase;
  final FatSecretClient? _fatSecretClient;
  Timer? _debounceTimer;

  /// Busca alimentos con debounce de 300ms.
  Stream<List<Food>> searchWithDebounce(String query) {
    final controller = StreamController<List<Food>>();

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () async {
      final results = await search(query);
      if (!controller.isClosed) {
        controller.add(results);
        await controller.close();
      }
    });

    if (query.trim().isEmpty) {
      _debounceTimer?.cancel();
      _getAllFoods().then((results) {
        if (!controller.isClosed) {
          controller.add(results);
          controller.close();
        }
      });
    }

    return controller.stream;
  }

  /// Busca alimentos en todas las fuentes.
  Future<List<Food>> search(String query) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return [];

    if (query.trim().isEmpty) {
      return _getAllFoods();
    }

    // 1. Buscar en BD local (personales + caché OFF)
    final localResults = await _searchLocal(query, userId);

    // 2. Si hay pocas coincidencias locales, buscar en FatSecret
    List<Food> fatSecretResults = [];
    if (localResults.length < 5 && _fatSecretClient != null) {
      fatSecretResults = await _searchFatSecret(query);
    }

    // 3. Merge y eliminar duplicados por nombre
    final allFoods = <String, Food>{};
    for (final food in localResults) {
      allFoods[food.name.toLowerCase()] = food;
    }
    for (final food in fatSecretResults) {
      final key = food.name.toLowerCase();
      if (!allFoods.containsKey(key)) {
        allFoods[key] = food;
      }
    }

    return allFoods.values.toList();
  }

  /// Busca en BD local.
  Future<List<Food>> _searchLocal(String query, String userId) async {
    try {
      final results = await _supabase
          .from('foods')
          .select()
          .or('user_id.eq.$userId,user_id.is.null')
          .or('name.ilike.%$query%,brand.ilike.%$query%')
          .order('name')
          .limit(20);

      return results.map(_rowToFood).toList();
    } catch (_) {
      return [];
    }
  }

  /// Busca en FatSecret API.
  Future<List<Food>> _searchFatSecret(String query) async {
    if (_fatSecretClient == null) return [];

    try {
      return await _fatSecretClient.searchFoods(query);
    } catch (_) {
      return [];
    }
  }

  /// Obtiene todos los alimentos del usuario + caché.
  Future<List<Food>> _getAllFoods() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return [];

    try {
      final results = await _supabase
          .from('foods')
          .select()
          .or('user_id.eq.$userId,user_id.is.null')
          .order('name')
          .limit(50);

      return results.map(_rowToFood).toList();
    } catch (_) {
      return [];
    }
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

  void dispose() {
    _debounceTimer?.cancel();
  }
}
